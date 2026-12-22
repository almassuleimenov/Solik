import { createHmac } from "node:crypto";
import { describe, expect, it } from "vitest";
import { ITEM } from "@/domain/catalog";
import { codeforcesKeyFromUrl } from "@/domain/codeforces";
import { planNotifications, quickLogs } from "@/domain/notifications";
import { todayResult, totalOf } from "@/domain/world";
import { sameSecret, verifyInitData } from "@/server/auth";
import { syncCodeforces } from "@/server/codeforces";
import { applyHealth, healthSchema } from "@/server/health";
import { handleUpdate, runAction, tick } from "@/server/service";
import { transact } from "@/server/store";
import { fakeNetwork, TestApp, type Call } from "./support";

const DAY = "2026-03-02";
const texts = (calls: Call[]) => calls.filter((c) => c.method === "sendMessage").map((c) => String(c.body.text));

async function started(options?: Parameters<typeof fakeNetwork>[0]) {
  const calls = fakeNetwork(options);
  const app = await TestApp.create();
  // Свежая копия и выключенный статус: тесты смотрят только на напоминания.
  await app.run({ type: "updateSettings", patch: { welcomed: true, statusMessage: false } });
  await transact(app.db, { now: app.now }, async (s) => {
    s.settings.lastWeeklyBackup = "2026-03-02T00:00:00Z";
    await s.tx.execute({ sql: "UPDATE settings SET value = ?", args: [JSON.stringify(s.settings)] });
  });
  const tickAt = async (wall: string) => (await tick(app.db, app.at(wall).now)).sent;
  return { app, calls, tickAt };
}

describe("расписание", () => {
  it("день целиком: каждое сообщение приходит один раз и вовремя", async () => {
    const { calls, tickAt } = await started();
    const log: string[] = [];
    // С полудня понедельника до полудня вторника, шаг пять минут.
    for (let m = 0; m <= 24 * 60; m += 5) {
      const wall = new Date(Date.parse("2026-03-02T12:00Z") + m * 60_000).toISOString().slice(0, 16);
      for (const key of await tickAt(wall)) log.push(`${wall.slice(8)} ${key}`);
    }
    expect(log).toEqual([
      "02T21:00 2026-03-02:evening",
      "03T00:00 2026-03-02:bedtime",
      "03T03:00 2026-03-02:last",
      "03T08:00 2026-03-03:morning",
    ]);
    const [evening, , last, morning] = texts(calls);
    expect(evening).toContain("Осталось 7 часов. Невыполнено: Тренировка");
    expect(last).toContain("Через час день закроется");
    expect(morning).toContain("Назначен штрафной квест");
    expect(morning).toContain("Стрик сброшен");
    expect(morning).toContain("Отжимания: 45 раз");
  });

  it("закрытый день не беспокоит, утром приходят обычные квесты", async () => {
    const { app, calls, tickAt } = await started();
    await app.complete(DAY);
    expect(await tickAt("2026-03-02T21:00")).toEqual([]);
    expect(await tickAt("2026-03-03T08:00")).toEqual(["2026-03-03:morning"]);
    expect(texts(calls).at(-1)).toContain("Ежедневные квесты получены");
  });

  it("опоздавший планировщик шлёт актуальное, а просроченное пропускает", async () => {
    const { calls, tickAt } = await started();
    expect(await tickAt("2026-03-02T23:10")).toEqual(["2026-03-02:evening"]);
    expect(texts(calls)[0]).toContain("Осталось 5 часов");
    expect(await tickAt("2026-03-03T03:40")).toEqual(["2026-03-02:last"]);
    expect(texts(calls)[1]).toContain("Через 20 мин");
    expect(await tickAt("2026-03-03T14:00")).toEqual([]);
  });

  it("сбой Telegram: ключ освобождается и сообщение уходит со второй попытки", async () => {
    let down = true;
    const { tickAt } = await started({
      telegram: () => Response.json(down ? { ok: false, error_code: 502 } : { ok: true, result: { message_id: 1 } }),
    });
    expect(await tickAt("2026-03-02T21:00")).toEqual([]);
    down = false;
    expect(await tickAt("2026-03-02T21:01")).toEqual(["2026-03-02:evening"]);
    expect(await tickAt("2026-03-02T21:02")).toEqual([]);
  });

  it("изменённое время уведомления действует сразу", async () => {
    const { app, tickAt } = await started();
    expect(await tickAt("2026-03-02T17:00")).toEqual([]);
    await app.run({ type: "updateSettings", patch: { eveningMinutes: 18 * 60 } });
    expect(await tickAt("2026-03-02T18:00")).toEqual(["2026-03-02:evening"]);
  });

  it("выключенные уведомления и отдых", async () => {
    const { app, tickAt } = await started();
    await app.run({ type: "setRest", day: DAY, rest: true });
    expect(await tickAt("2026-03-02T21:00")).toEqual([]);
    await app.run({ type: "updateSettings", patch: { notificationsEnabled: false } });
    expect(planNotifications(await app.world(), "2026-03-02T21:00")).toEqual([]);
  });

  it("воскресенье: рефлексия, пока неделя не подведена", async () => {
    const { app, tickAt } = await started();
    app.at("2026-03-08T19:00");
    await app.world();
    expect(await tickAt("2026-03-08T20:00")).toEqual(["2026-03-08:weekly"]);
    await app.run({ type: "saveReflection", period: "2026-W10", wentWell: "Да", wentWrong: "", change: "" });
    expect(planNotifications(await app.world(), "2026-03-08T20:00").some((n) => n.kind === "weekly")).toBe(false);
  });

  it("раз в неделю бот присылает копию", async () => {
    const { app, calls, tickAt } = await started();
    await tickAt("2026-03-09T12:00");
    await tickAt("2026-03-09T12:01");
    expect(calls.filter((c) => c.method === "sendDocument")).toHaveLength(1);
    expect((await app.run({ type: "listBackups" })).result).toHaveLength(1);
  });

  it("до первого открытия бот молчит", async () => {
    const calls = fakeNetwork();
    const app = await TestApp.create();
    await app.world();
    await tick(app.db, app.at("2026-03-02T21:00").now);
    expect(calls).toEqual([]);
  });
});

describe("чат", () => {
  const press = (app: TestApp, data: string, from = 42) =>
    handleUpdate(app.db, { callback_query: { id: "q", data, from: { id: from }, message: { message_id: 5 } } }, app.now);
  const answers = (calls: Call[]) => calls.filter((c) => c.method === "answerCallbackQuery").map((c) => c.body.text);

  it("кнопка закрывает норму один раз", async () => {
    const { app, calls } = await started();
    await app.add("pushups", 10);
    await press(app, `log:${DAY}:pushups`);
    await press(app, `log:${DAY}:pushups`);
    await press(app, "log:2026-03-01:squats");
    expect(answers(calls)).toEqual(["Записано. Отжимания: +20 раз", "Уже засчитано.", "Этот день уже закончился."]);
    expect(totalOf(await app.world(), "pushups")).toBe(30);
  });
  it("штраф закрывается кнопкой с повышенной нормой", async () => {
    const { app } = await started();
    app.at("2026-03-03T09:00");
    expect(quickLogs(await app.world())[0]).toMatchObject({ itemId: "pushups", amount: 45 });
    await press(app, "log:2026-03-03:pushups");
    expect(todayResult(await app.world()).penalty!.isDone).toBe(true);
  });
  it("отбой и подъём из чата", async () => {
    const { app, calls } = await started();
    await press(app.at("2026-03-02T23:55"), "bed");
    await press(app.at("2026-03-03T07:00"), "wake");
    await press(app, "wake");
    expect(answers(calls)[1]).toContain("Сон записан");
    expect(answers(calls)[2]).toContain("Отбой не отмечен");
    expect((await app.world()).sleeps).toHaveLength(1);
  });
  it("чужой не может ни записать, ни прочитать", async () => {
    const { app, calls } = await started();
    await press(app, `log:${DAY}:pushups`, 7);
    await handleUpdate(app.db, { message: { text: "/backup", chat: { id: 7 }, from: { id: 7 } } }, app.now);
    expect(calls).toEqual([]);
    await handleUpdate(app.db, { message: { text: "/start", chat: { id: 7 }, from: { id: 7 } } }, app.now);
    expect(texts(calls)).toEqual(["Это личное приложение. Твой Telegram ID: 7"]);
    expect((await app.world()).entries).toEqual([]);
  });
  it("статус: одно закреплённое сообщение, которое правится", async () => {
    const { app, calls } = await started();
    const act = async (action: Parameters<typeof runAction>[1]) =>
      (await runAction(app.db, action, app.now, "UTC")).afterwards();
    await act({ type: "updateSettings", patch: { statusMessage: true } });
    await act({ type: "load" });
    await act({ type: "addProblem", day: DAY, platform: "AtCoder", title: "a", url: "", topic: "" });
    await act({ type: "addProblem", day: DAY, platform: "AtCoder", title: "b", url: "", topic: "" });
    expect(calls.map((c) => c.method)).toEqual(["sendMessage", "pinChatMessage", "editMessageText"]);
    expect(calls[2]!.body.text).toContain("Сегодня 1 из 6");
  });
});

describe("подпись Telegram", () => {
  const token = "1:test";
  const now = new Date("2026-03-02T12:00Z");
  const sign = (fields: Record<string, string>, key = token) => {
    const check = Object.entries(fields).map(([k, v]) => `${k}=${v}`).sort().join("\n");
    const secret = createHmac("sha256", "WebAppData").update(key).digest();
    return new URLSearchParams({ ...fields, hash: createHmac("sha256", secret).update(check).digest("hex") }).toString();
  };
  const fields = { auth_date: String(now.getTime() / 1000 - 60), user: '{"id":42,"first_name":"Имя & Ко"}', query_id: "x" };

  it("верная принимается, подделка, чужой токен и старая — нет", () => {
    expect(verifyInitData(sign(fields), token, now)).toEqual({ user: 42 });
    expect(verifyInitData(sign(fields).replace("42", "43"), token, now)).toEqual({ problem: "signature" });
    expect(verifyInitData(sign(fields, "2:other"), token, now)).toEqual({ problem: "signature" });
    expect(verifyInitData(sign({ ...fields, auth_date: String(now.getTime() / 1000 - 90_000) }), token, now)).toEqual({ problem: "expired" });
    expect(verifyInitData(sign({ user: fields.user }), token, now)).toEqual({ problem: "expired" });
    expect(verifyInitData(sign(fields, ""), "", now)).toEqual({ problem: "signature" });
    expect(verifyInitData("", token, now)).toEqual({ problem: "signature" });
  });
  it("пустой секрет не подходит ни к чему", () => {
    expect([sameSecret("", ""), sameSecret("a", "a"), sameSecret("a", "b")]).toEqual([false, true, false]);
  });
});

describe("Codeforces", () => {
  const submission = (contest: number, index: string, at: string, verdict = "OK") => ({
    verdict,
    creationTimeSeconds: Date.parse(`${at}Z`) / 1000,
    problem: { contestId: contest, index, name: "Задача", rating: 1500, tags: ["dp"] },
  });
  const api = (list: unknown[]) => (url: URL) => {
    if (url.pathname.endsWith("user.info")) return [{ rating: 1650 }];
    const from = Number(url.searchParams.get("from")) - 1;
    return list.slice(from, from + Number(url.searchParams.get("count")));
  };
  const quick = { force: true, pageDelay: 0 };

  it("засчитывает принятые, без дублей и по игровым дням", async () => {
    const { app } = await started({
      codeforces: api([
        submission(1, "C", "2026-03-03T02:00"),
        submission(1, "A", "2026-03-02T11:00"),
        submission(1, "A", "2026-03-02T10:00"),
        submission(1, "B", "2026-03-02T09:00", "WRONG_ANSWER"),
        submission(2, "A", "2026-02-28T09:00"),
      ]),
    });
    await app.run({ type: "updateSettings", patch: { cfHandle: "x" } });
    app.at("2026-03-03T03:00");
    expect(await syncCodeforces(app.db, app.now, quick)).toEqual({ added: 2, rating: 1650, changed: true });
    expect(await syncCodeforces(app.db, app.now, quick)).toEqual({ added: 0, rating: 1650, changed: false });
    const world = await app.world();
    // Решено в 02:00 третьего числа: это ещё второе.
    expect(totalOf(world, ITEM.solved, DAY, DAY)).toBe(2);
    expect(world.entries[0]).toMatchObject({ source: "codeforces", topic: "dp" });
  });
  it("листает страницы", async () => {
    const list = Array.from({ length: 450 }, (_, i) => submission(1000 + i, "A", "2026-03-02T11:00"));
    const { app } = await started({ codeforces: api(list) });
    await app.run({ type: "updateSettings", patch: { cfHandle: "x" } });
    expect((await syncCodeforces(app.db, app.now, quick))!.added).toBe(450);
  });
  it("не чаще раза в десять минут, без хэндла запросов нет", async () => {
    const { app } = await started({ codeforces: api([]) });
    expect(await syncCodeforces(app.db, app.now, quick)).toBeNull();
    await app.run({ type: "updateSettings", patch: { cfHandle: "x" } });
    const later = (m: number) => syncCodeforces(app.db, new Date(app.now.getTime() + m * 60_000), { pageDelay: 0 });
    expect(await later(0)).not.toBeNull();
    expect(await later(9)).toBeNull();
    expect(await later(10)).not.toBeNull();
  });
  it("сбои превращаются в понятные ошибки, расписание их переживает", async () => {
    let answer: () => unknown = () => new Response("<html>", { status: 503 });
    const { app, tickAt } = await started({ codeforces: () => answer() });
    await app.run({ type: "updateSettings", patch: { cfHandle: "x" } });
    await expect(syncCodeforces(app.db, app.now, quick)).rejects.toThrow("временно недоступен");
    answer = () => Response.json({ status: "FAILED", comment: "handle not found" });
    await expect(syncCodeforces(app.db, app.now, quick)).rejects.toThrow("Хэндл не найден");
    answer = () => { throw new TypeError("offline"); };
    await expect(syncCodeforces(app.db, app.now, quick)).rejects.toThrow("Нет связи");
    expect(await tickAt("2026-03-02T21:00")).toEqual(["2026-03-02:evening"]);
  });
  it("ключ из ссылок разного вида", () => {
    expect(codeforcesKeyFromUrl("https://codeforces.com/contest/1700/problem/B1")).toBe("cf:1700-B1");
    expect(codeforcesKeyFromUrl("https://m1.codeforces.com/gym/100001/problem/C")).toBe("cf:100001-C");
    for (const url of ["https://atcoder.jp/contests/abc1", "https://evilcodeforces.com/contest/1/problem/A", "::", ""]) {
      expect(codeforcesKeyFromUrl(url)).toBeNull();
    }
  });
});

it("Apple Health: итоги обновляются, ручной сон не затирается", async () => {
  const app = await TestApp.create();
  await app.world();
  const send = (body: object) => transact(app.db, { now: app.now }, (s) => applyHealth(s, healthSchema.parse(body)));
  await send({ steps: "4 200", runKm: "5,234", gymMinutes: "" });
  await send({ steps: 9000, bedAt: "2026-03-01T23:40:00+05:00", wakeAt: "2026-03-02T07:10:00+05:00" });
  let world = await app.world();
  expect([totalOf(world, ITEM.steps), totalOf(world, ITEM.runKm)]).toEqual([9000, 5.23]);
  expect(world.sleeps[0]).toMatchObject({ bedAt: "2026-03-01T23:40", source: "health" });
  await app.run({ type: "logSleep", bedAt: "2026-03-01T22:00", wakeAt: "2026-03-02T06:00" });
  await send({ bedAt: "2026-03-01T23:40", wakeAt: "2026-03-02T07:10" });
  world = await app.world();
  expect(world.sleeps[0]).toMatchObject({ bedAt: "2026-03-01T22:00", source: "manual" });
});
