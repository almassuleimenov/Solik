import { describe, expect, it } from "vitest";
import * as f from "@/domain/format";
import * as t from "@/domain/time";

describe("конец дня в 04:00", () => {
  it("03:59 — ещё вчера, 04:00 — уже сегодня", () => {
    expect(t.gameDay("2026-05-10T03:59", 240)).toBe("2026-05-09");
    expect(t.gameDay("2026-05-10T04:00", 240)).toBe("2026-05-10");
    expect(t.gameDay("2026-05-10T23:59", 240)).toBe("2026-05-10");
  });
  it("ночь на 1 января относится к прошлому году", () => {
    const day = t.gameDay("2027-01-01T02:00", 240);
    expect(day).toBe("2026-12-31");
    expect(t.weekOf(day).key).toBe("2026-W53");
    expect(t.monthKey(day)).toBe("2026-12");
  });
  it("ночь на понедельник относится к прошлой неделе", () => {
    expect(t.weekOf(t.gameDay("2026-12-21T03:59", 240)).key).toBe("2026-W51");
    expect(t.weekOf(t.gameDay("2026-12-21T04:00", 240)).key).toBe("2026-W52");
  });
  it("ночь на 1 марта: високосный и обычный год", () => {
    expect(t.gameDay("2028-03-01T01:00", 240)).toBe("2028-02-29");
    expect(t.gameDay("2027-03-01T01:00", 240)).toBe("2027-02-28");
  });
  it("конец дня можно поставить на полночь", () => {
    expect(t.gameDay("2026-05-10T00:00", 0)).toBe("2026-05-10");
    expect(t.endOfDay("2026-05-10", 0)).toBe("2026-05-11T00:00");
  });
  it("часы пояса, включая полночь", () => {
    expect(t.wallIn("Asia/Almaty", new Date("2026-05-09T19:00Z"))).toBe("2026-05-10T00:00");
    expect(t.wallIn("Asia/Seoul", new Date("2026-05-09T19:00Z"))).toBe("2026-05-10T04:00");
  });
});

describe("недели и месяцы", () => {
  it("в 2026 году 53 недели", () => {
    const week = t.weekOf("2027-01-01");
    expect(week.key).toBe("2026-W53");
    expect(t.weekOf(t.addDays(week.monday, 7)).key).toBe("2027-W01");
  });
  it("ключ недели разбирается обратно", () => {
    for (let d = "2024-12-20"; d < "2027"; d = t.addDays(d, 5)) {
      const week = t.weekOf(d);
      expect(t.parseWeek(week.key)).toEqual(week);
      expect(week.monday <= d && d <= week.sunday).toBe(true);
    }
  });
  it("границы месяца", () => {
    expect(t.monthLast("2028-02")).toBe("2028-02-29");
    expect(t.monthLast("2026-12")).toBe("2026-12-31");
    expect(t.previousMonth("2026-01")).toBe("2025-12");
    const weeks = t.monthWeeks("2028-02");
    expect(weeks[0]!.monday <= "2028-02-01" && weeks.at(-1)!.sunday >= "2028-02-29").toBe(true);
  });
  it("неверные даты отвергаются", () => {
    expect(["2026-02-31", "вчера", "2026-13-01"].some(t.isDay)).toBe(false);
    expect(t.isWall("2026-02-28T24:00")).toBe(false);
    expect(t.isWall("2026-02-28T23:59")).toBe(true);
  });
});

it("русские форматы", () => {
  expect([1, 12, 23].map(f.countDays)).toEqual(["1 день", "12 дней", "23 дня"]);
  expect(f.formatDayLong("2026-12-21")).toBe("Понедельник, 21 декабря");
  expect(f.formatMonth("2026-12")).toBe("Декабрь 2026");
  expect(f.formatWeekRange(t.weekOf("2026-12-21"))).toBe("21–27 декабря");
  expect([2.5, 3].map(f.formatNumber)).toEqual(["2,5", "3"]);
  expect(["1 500,5", "abc", "1e999", ""].map(f.parseNumber)).toEqual([1500.5, null, null, null]);
});
