import { describe, expect, it } from "vitest";
import { exportJson, saveBackup } from "@/server/backup";
import { migrate } from "@/server/schema";
import { TestApp, tempDb } from "./support";

const DAY = "2026-03-02";

async function filled() {
  const app = await TestApp.create();
  await app.complete(DAY);
  await app.run({ type: "setNote", day: DAY, note: "Мысль дня" });
  await app.run({ type: "addIncome", day: DAY, amount: 99.5, currency: "USD", client: "Клиент", note: "" });
  return app;
}

describe("копии", () => {
  it("экспорт и импорт возвращают те же данные", async () => {
    const source = await filled();
    const data = await exportJson(source.db, source.now);
    const target = await TestApp.create();
    const { world } = await target.run({ type: "importBackup", data });
    const original = await source.world();
    for (const key of ["entries", "incomes", "days", "sleeps", "titles", "normSets"] as const) {
      expect(world[key]).toEqual(original[key]);
    }
    expect(world.game.totalXp).toBe(original.game.totalXp);
  });

  it("принимает копию с iPhone: свой формат дат, без новых настроек", async () => {
    const source = await filled();
    const json = JSON.parse(await exportJson(source.db, source.now));
    json.tables.settings = [
      { key: "app", value: JSON.stringify({ nickname: "Алмас", cfSyncedAt: "2026-03-01T10:00:00.000", celebratedLevel: 2 }) },
    ];
    json.tables.sleep_logs = [
      { date: DAY, bed_at: "2026-03-01T23:15:00.000", wake_at: "2026-03-02T07:00:00.000", source: "manual" },
    ];
    const app = await TestApp.create();
    const { world } = await app.run({ type: "importBackup", data: JSON.stringify(json) });
    expect(world.settings).toMatchObject({ nickname: "Алмас", timezone: "UTC", cfSyncedAt: null, morningMinutes: 480 });
    expect(world.sleeps[0]!.bedAt).toBe("2026-03-01T23:15");
  });

  it("испорченный файл отклоняется, данные остаются", async () => {
    const app = await filled();
    const before = await app.world();
    const good = await exportJson(app.db, app.now);
    const broken = (change: (json: { schemaVersion: number; tables: Record<string, Record<string, unknown>[]> }) => void) => {
      const json = JSON.parse(good);
      change(json);
      return JSON.stringify(json);
    };
    const cases: [string, string][] = [
      ["{", "не JSON"],
      ["null", "Это не резервная"],
      ['{"format":"x"}', "Это не резервная"],
      [broken((j) => (j.schemaVersion = 99)), "более новой"],
      [broken((j) => delete j.tables.entries), "нет таблицы"],
      [broken((j) => (j.tables.entries![0]!.amount = "много")), "entries.amount"],
      [broken((j) => (j.tables.days![0]!.date = "2026-02-31")), "days.date"],
      [broken((j) => (j.tables.categories = [])), "не все категории"],
      [broken((j) => (j.tables.entries![0]!.subject_id = 77)), "связи"],
    ];
    for (const [data, message] of cases) {
      await expect(app.run({ type: "importBackup", data })).rejects.toThrow(message);
    }
    // Ошибка уже во время вставки: повтор ключа откатывает всю замену.
    const duplicate = broken((j) => j.tables.days!.push(j.tables.days![0]!));
    await expect(app.run({ type: "importBackup", data: duplicate })).rejects.toThrow();
    expect((await app.world()).entries).toEqual(before.entries);
  });

  it("сброс сохраняет настройки, а копия до него возвращает прогресс", async () => {
    const app = await filled();
    await app.run({ type: "updateSettings", patch: { nickname: "Джин" } });
    const reset = await app.run({ type: "resetProgress" });
    expect(reset.world.game.totalXp).toBe(0);
    expect(reset.world.settings.nickname).toBe("Джин");
    const list = (await app.run({ type: "listBackups" })).result as { id: number; label: string }[];
    expect(list.map((b) => b.label)).toEqual(["Перед сбросом"]);
    const back = await app.run({ type: "restoreBackup", id: list[0]!.id });
    expect(back.world.incomes).toHaveLength(1);
  });

  it("хранится не больше четырёх еженедельных копий", async () => {
    const db = await tempDb();
    for (let i = 0; i < 6; i++) await saveBackup(db, "weekly", new Date(2026, 0, 1 + i * 7));
    expect((await db.execute("SELECT id FROM backups")).rows.map((r) => r.id)).toEqual([3, 4, 5, 6]);
  });
});

describe("миграции", () => {
  const steps = { 2: ["ALTER TABLE entries ADD COLUMN mood TEXT"] };
  it("перед обновлением делается копия, данные переживают шаг", async () => {
    const app = await filled();
    await migrate(app.db, () => saveBackup(app.db, "before-migration", app.now), steps, 2);
    expect((await app.db.execute("SELECT count(*) AS n FROM backups")).rows[0]!.n).toBe(1);
    expect((await app.world()).entries.length).toBeGreaterThan(5);
  });
  it("без копии обновление не начинается, без шага — ошибка", async () => {
    const db = await tempDb();
    await expect(migrate(db, async () => Promise.reject(new Error("диск")), steps, 2)).rejects.toThrow("диск");
    await expect(migrate(db, async () => {}, {}, 2)).rejects.toThrow("Нет шага");
    await expect(migrate(db, async () => {}, steps, 0)).rejects.toThrow("новее");
    expect((await db.execute("SELECT value FROM meta WHERE key='schema_version'")).rows[0]!.value).toBe("1");
  });
});
