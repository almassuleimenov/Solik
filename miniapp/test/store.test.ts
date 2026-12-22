import { describe, expect, it } from "vitest";
import { ITEM } from "@/domain/catalog";
import { bossProgress } from "@/domain/bosses";
import { periodStats } from "@/domain/stats";
import { dayRange } from "@/domain/time";
import { todayResult, totalOf } from "@/domain/world";
import { TestApp } from "./support";

const DAY = "2026-03-02";

describe("дни и нормы", () => {
  it("пропущенные дни появляются сами", async () => {
    const app = await TestApp.create();
    await app.world();
    const world = await app.at("2026-03-06T12:00").world();
    expect(world.days.map((d) => d.date)).toEqual(dayRange(DAY, "2026-03-06"));
    expect(world.normSets).toHaveLength(1);
  });
  it("изменение норм не трогает прошлое", async () => {
    const app = await TestApp.create();
    await app.world();
    app.at("2026-03-03T12:00");
    const { world } = await app.run({ type: "updateItem", id: "pushups", target: 50 });
    const target = (day: string) => world.game.days.get(day)!.categories[0]!.items[0]!.norm.target;
    expect([target(DAY), target("2026-03-03")]).toEqual([30, 50]);
  });
  it("выключенная категория исчезает только сегодня", async () => {
    const app = await TestApp.create();
    await app.world();
    app.at("2026-03-03T12:00");
    const { world } = await app.run({ type: "updateCategory", id: "agi", enabled: false });
    expect(world.game.days.get(DAY)!.categories).toHaveLength(6);
    expect(todayResult(world).categories).toHaveLength(5);
  });
  it("все категории выключены: день пуст, приложение живо", async () => {
    const app = await TestApp.create();
    for (const id of ["str", "agi", "int", "lang", "wealth", "vit"] as const) {
      await app.run({ type: "updateCategory", id, enabled: false });
    }
    expect(todayResult(await app.world()).categories).toEqual([]);
  });
  it("новый пояс телефона меняет сегодняшний день", async () => {
    const app = (await TestApp.create()).at("2026-03-02T20:00");
    expect((await app.run({ type: "load" }, { timezone: "Asia/Almaty" })).world.today).toBe(DAY);
    expect((await app.run({ type: "load" }, { timezone: "Asia/Seoul" })).world.today).toBe("2026-03-03");
    // Испорченный заголовок не меняет ничего.
    expect((await app.run({ type: "load" }, { timezone: "Mars/Base" })).world.settings.timezone).toBe("Asia/Seoul");
  });
});

describe("записи", () => {
  it("закрытый день даёт стрик, титул и уровень", async () => {
    const app = await TestApp.create();
    await app.complete(DAY);
    const world = await app.world();
    expect(todayResult(world).isComplete).toBe(true);
    expect(world.game.streak).toBe(1);
    expect(world.titles.map((t) => t.id)).toContain("first_day");
    expect(world.settings.celebratedLevel).toBe(world.game.level);
    // Повторный проход наград не дублирует.
    expect((await app.run({ type: "load" })).fresh).toEqual([]);
  });
  it("событие ждёт, пока окно не увидят", async () => {
    const app = await TestApp.create();
    await app.complete(DAY);
    const { state } = await app.run({ type: "load" });
    expect(state.events.length).toBeGreaterThan(1);
    const after = await app.run({ type: "ackEvents", ids: state.events.map((e) => e.id) });
    expect(after.state.events).toEqual([]);
  });
  it("удалённую запись можно вернуть", async () => {
    const app = await TestApp.create();
    const { world } = await app.run({ type: "addEntry", day: DAY, itemId: ITEM.korean, amount: 25, activity: "Слова" });
    const entry = world.entries[0]!;
    expect((await app.run({ type: "deleteEntry", id: entry.id })).world.entries).toEqual([]);
    expect((await app.run({ type: "restoreEntry", entry })).world.entries).toEqual([entry]);
  });
  it("задача по ссылке засчитывается один раз", async () => {
    const app = await TestApp.create();
    const problem = { type: "addProblem", day: DAY, platform: "Codeforces", title: "", topic: "" } as const;
    await app.run({ ...problem, url: "https://codeforces.com/contest/7/problem/a" });
    await expect(app.run({ ...problem, url: "https://codeforces.com/problemset/problem/7/A" })).rejects.toThrow("уже засчитана");
    await expect(app.run({ ...problem, url: "javascript:alert(1)" })).rejects.toThrow("https");
    expect(totalOf(await app.world(), ITEM.solved)).toBe(1);
  });
  it("в будущее и до начала игры писать нельзя, и ошибка ничего не меняет", async () => {
    const app = await TestApp.create();
    await app.world();
    await expect(app.add("pushups", 10, "2026-03-03")).rejects.toThrow("не наступил");
    await expect(app.add("pushups", 10, "2026-01-01")).rejects.toThrow();
    await expect(app.add("нет такого", 10)).rejects.toThrow("больше нет");
    expect((await app.world()).entries).toEqual([]);
  });
  it("лимит отдыха действует на неделю", async () => {
    const app = await TestApp.create();
    await app.run({ type: "setRest", day: "2026-03-03", rest: true });
    await expect(app.run({ type: "setRest", day: "2026-03-04", rest: true })).rejects.toThrow("лимит 1 день");
    await app.run({ type: "setRest", day: "2026-03-09", rest: true });
    await expect(app.run({ type: "setRest", day: "2026-03-01", rest: true })).rejects.toThrow("задним числом");
    // Заранее отмеченный отдых получает нормы, когда наступает.
    const world = await app.at("2026-03-03T12:00").world();
    expect(todayResult(world)).toMatchObject({ isRest: true });
    expect(todayResult(world).categories).toHaveLength(6);
  });
  it("«ложусь» и «проснулся» записывают сон в день пробуждения", async () => {
    const app = (await TestApp.create()).at("2026-03-02T23:50");
    await app.run({ type: "goToBed" });
    const { world } = await app.at("2026-03-03T07:30").run({ type: "wakeUp" });
    expect(world.sleeps).toEqual([
      { date: "2026-03-03", bedAt: "2026-03-02T23:50", wakeAt: "2026-03-03T07:30", source: "manual" },
    ]);
    expect(world.settings.pendingBedAt).toBeNull();
    expect(todayResult(world).categories.find((c) => c.id === "vit")!.isDone).toBe(true);
  });
  it("настройки: границы проверяются, чужие поля не пролезают", async () => {
    const app = await TestApp.create();
    await expect(app.run({ type: "updateSettings", patch: { dayEndMinutes: 900 } })).rejects.toThrow("границ");
    const { world } = await app.run({ type: "updateSettings", patch: { nickname: " Джин ", celebratedLevel: 99 } });
    expect(world.settings).toMatchObject({ nickname: "Джин", celebratedLevel: 1 });
  });
});

describe("боссы", () => {
  const boss = {
    type: "createBoss", title: "Доход", unit: "", startValue: 0, targetValue: 1000, period: "month",
    deadline: "2026-03-31", rewardXp: 500, rewardTitle: "Купец",
  } as const;
  it("победа даёт XP и титул; доход до создания цели считается", async () => {
    const app = await TestApp.create();
    await app.run({ type: "addIncome", day: DAY, amount: 1, currency: "USD", client: "", note: "" });
    const made = await app.run({ ...boss, metric: "income" });
    expect(bossProgress(made.world.bosses[0]!, made.world)).toMatchObject({ value: 500, fraction: 0.5, status: "active" });
    const won = await app.run({ type: "addIncome", day: DAY, amount: 500, currency: "KZT", client: "", note: "" });
    expect(won.fresh.map((e) => e.type)).toEqual(["boss", "title", "title", "level"]);
    expect(won.world.game.totalXp).toBe(500);
    expect(won.world.titles.map((t) => t.name).sort()).toEqual(["Купец", "Победитель босса"]);
    expect((await app.run({ type: "deleteBoss", id: won.world.bosses[0]!.id })).world.game.totalXp).toBe(0);
  });
  it("просроченного босса победить нельзя", async () => {
    const app = await TestApp.create();
    const { world } = await app.run({ ...boss, metric: "manual" });
    app.at("2026-04-01T12:00");
    const late = await app.run({ type: "setBossValue", id: world.bosses[0]!.id, value: 5000 });
    expect(bossProgress(late.world.bosses[0]!, late.world).status).toBe("escaped");
  });
});

it("итоги периода складываются из дней", async () => {
  const app = await TestApp.create();
  await app.complete(DAY);
  const world = await app.at("2026-03-04T12:00").world();
  const stats = periodStats(world, dayRange(DAY, "2026-03-08"));
  expect(stats).toMatchObject({ completed: 1, failed: 1, rest: 0, averageSleep: 480 });
  expect(stats.days).toHaveLength(3);
  expect(stats.completion.str).toBeCloseTo(1 / 3);
  expect(stats.totals[ITEM.korean]).toBe(30);
});

it("окно о провале показывается один раз", async () => {
  const app = await TestApp.create();
  await app.world();
  app.at("2026-03-03T09:00");
  const first = await app.run({ type: "load" }, { includeFailure: true });
  expect(first.fresh).toEqual([{ type: "failed", lostXp: 0, penaltyIgnored: false, misses: 1 }]);
  expect((await app.run({ type: "load" }, { includeFailure: true })).fresh).toEqual([]);
});
