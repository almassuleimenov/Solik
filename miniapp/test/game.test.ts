import { describe, expect, it } from "vitest";
import { BEDTIME_UNIT, ITEM, minuteOfDayFromNoon, minutesAfterNoon, type CategoryId } from "@/domain/catalog";
import { evaluateItem, overflowBonus, progressFor, rankFor, replay, xpToNext, type DayInput, type Norm } from "@/domain/game";
import { addDays } from "@/domain/time";

const norm = (itemId: string, categoryId: CategoryId, target: number, more: Partial<Norm> = {}): Norm => ({
  itemId, categoryId, target, name: itemId, unit: "раз", xpWeight: 1, anyItem: false, sort: 0, ...more,
});
const pushups = norm("pushups", "str", 30);
const squats = norm("squats", "str", 30, { sort: 1 });
const solved = norm(ITEM.solved, "agi", 1);
const bed = norm(ITEM.bedtime, "vit", 750, { unit: BEDTIME_UNIT });
const NORMS = [pushups, solved];
const FULL = { pushups: 30, [ITEM.solved]: 1 };
const start = "2026-03-02";
const on = (n: number) => addDays(start, n);
const day = (n: number, amounts: Record<string, number>, more: Partial<DayInput> = {}): DayInput => ({
  day: on(n), norms: NORMS, amounts, isRest: false, ...more,
});
const run = (days: DayInput[], today = days.length - 1) => replay(days, on(today));

describe("XP", () => {
  it("закрытый день: база категорий и бонус", () => {
    const r = run([day(0, FULL)]).days.get(start)!;
    expect([r.xp, r.fullDayXp, r.isComplete]).toEqual([300, 100, true]);
  });
  it("частично закрытая категория даёт долю базы без бонусов", () => {
    const r = run([day(0, { pushups: 300 }, { norms: [pushups, squats] })]).days.get(start)!;
    expect([r.xp, r.fullDayXp]).toEqual([50, 0]);
  });
  it("бонус сверх нормы убывает и не превышает половины базы", () => {
    expect([0, 1, 1000].map((n) => overflowBonus(100, n))).toEqual([0, 32, 50]);
    expect(overflowBonus(100, 2) - 32).toBeLessThan(32);
  });
  it("вес категории масштабирует XP", () => {
    const g = run([day(0, { [ITEM.solved]: 1 }, { norms: [{ ...solved, xpWeight: 2 }] })]);
    expect(g.categoryXp.agi).toBe(200);
  });
  it("в режиме «любой пункт» хватает одного", () => {
    const norms = [norm("a", "int", 60, { anyItem: true }), norm("b", "int", 1, { anyItem: true })];
    const r = run([day(0, { b: 1 }, { norms })]).days.get(start)!;
    expect([r.isComplete, r.xp]).toEqual([true, 200]);
  });
  it("награда за босса попадает в свой день", () => {
    expect(replay([day(0, {})], start, new Map([[start, 500]])).totalXp).toBe(500);
  });
});

describe("сон", () => {
  it("23:40 раньше 00:30, а 01:00 — позже", () => {
    const done = (m: number) => evaluateItem(bed, minutesAfterNoon(m)).isDone;
    expect([1420, 30, 60].map(done)).toEqual([true, true, false]);
    expect(evaluateItem(bed, null).isDone).toBe(false);
  });
  it("минуты от полудня обратимы", () => {
    for (let m = 0; m < 1440; m += 7) expect(minuteOfDayFromNoon(minutesAfterNoon(m))).toBe(m);
  });
});

describe("уровни и ранги", () => {
  it("порог уровня: ровно и на единицу меньше", () => {
    expect(progressFor(xpToNext(1) - 1).level).toBe(1);
    expect(progressFor(xpToNext(1))).toMatchObject({ level: 2, xpInto: 0 });
  });
  it("кривая растёт, потолок — 100", () => {
    for (let l = 1; l < 98; l++) expect(xpToNext(l + 1)).toBeGreaterThan(xpToNext(l));
    expect(progressFor(2 ** 40)).toMatchObject({ level: 100, fraction: 1 });
    expect(progressFor(-5).level).toBe(1);
  });
  it("границы рангов", () => {
    expect([9, 10, 74, 75, 100].map((l) => rankFor(l).short)).toEqual(["E", "D", "A", "S", "NL"]);
  });
});

describe("стрик", () => {
  it("растёт на закрытых днях, рекорд сохраняется", () => {
    expect(run([day(0, FULL), day(1, FULL), day(2, {}), day(3, FULL)])).toMatchObject({ streak: 1, bestStreak: 2 });
  });
  it("незакрытый сегодняшний день стрик не сбрасывает", () => {
    const g = run([day(0, FULL), day(1, {})]);
    expect([g.streak, g.days.get(on(1))!.isFailed]).toEqual([1, false]);
  });
  it("отдых сохраняет стрик и не даёт XP", () => {
    const g = run([day(0, FULL), day(1, FULL, { isRest: true }), day(2, FULL)]);
    expect([g.streak, g.days.get(on(1))!.xp]).toEqual([2, 0]);
  });
});

describe("штрафной квест", () => {
  it("назначается за самый проваленный пункт", () => {
    const p = run([day(0, { pushups: 20 }), day(1, {})]).days.get(on(1))!.penalty!;
    expect([p.norm.itemId, p.required, p.failedDay]).toEqual([ITEM.solved, 2, start]);
  });
  it("после закрытого дня штрафа нет", () => {
    expect(run([day(0, FULL), day(1, {})]).days.get(on(1))!.penalty).toBeNull();
  });
  it("выполненный штраф не списывает XP", () => {
    const r = run([day(0, {}), day(1, { pushups: 45, [ITEM.solved]: 1 }), day(2, {})]).days.get(on(1))!;
    expect([r.penalty!.isDone, r.penaltyXp]).toEqual([true, 0]);
  });
  it("невыполненный списывается, когда день закончился, но не отнимает уровень", () => {
    expect(run([day(0, FULL), day(1, {}), day(2, {})]).days.get(on(2))!.penaltyXp).toBe(0);
    const closed = run([day(0, FULL), day(1, {}), day(2, {}), day(3, {})]);
    expect(closed.days.get(on(2))).toMatchObject({ misses: 2, penaltyXp: 100 });
    expect(closed.level).toBe(2);
  });
  it("отдых переносит штраф на завтра", () => {
    const g = run([day(0, {}), day(1, {}, { isRest: true }), day(2, {})]);
    expect(g.days.get(on(1))!.penalty).toBeNull();
    expect(g.days.get(on(2))!.penalty!.failedDay).toBe(start);
  });
  it("за проваленный сон штраф уходит в другую категорию", () => {
    const norms = [...NORMS, bed];
    const g = run([day(0, FULL, { norms }), day(1, {}, { norms })]);
    expect(g.days.get(on(1))!.penalty!.norm.itemId).toBe("pushups");
  });
});

it("дни после сегодняшнего не учитываются", () => {
  const g = run([day(0, FULL), day(1, FULL)], 0);
  expect([g.days.size, g.streak]).toEqual([1, 1]);
});
