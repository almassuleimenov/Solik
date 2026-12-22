/**
 * Игровое время. Два строковых типа вместо Date:
 *   Day  — «2026-03-02», календарная дата без пояса;
 *   Wall — «2026-03-02T23:40», показания часов без пояса.
 * ISO-строки сравниваются как обычные строки, а смена пояса не сдвигает историю.
 */
export type Day = string;
export type Wall = string;

const DAY_MS = 86_400_000;
const pad = (n: number, width = 2) => String(n).padStart(width, "0");
const utc = (day: Day) => Date.parse(`${day}T00:00Z`);

export const makeDay = (year: number, month: number, day: number): Day =>
  new Date(Date.UTC(year, month - 1, day)).toISOString().slice(0, 10);

/** Отвергает и мусор, и 31 февраля. */
export function isDay(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const ms = utc(value);
  return !Number.isNaN(ms) && new Date(ms).toISOString().slice(0, 10) === value;
}

export const isWall = (value: string): boolean =>
  isDay(value.slice(0, 10)) && /^T([01]\d|2[0-3]):[0-5]\d$/.test(value.slice(10));

export const yearOf = (day: Day) => Number(day.slice(0, 4));
export const monthOf = (day: Day) => Number(day.slice(5, 7));
export const dateOf = (day: Day) => Number(day.slice(8, 10));

export const addDays = (day: Day, count: number): Day =>
  new Date(utc(day) + count * DAY_MS).toISOString().slice(0, 10);

export const daysBetween = (from: Day, to: Day) => Math.round((utc(to) - utc(from)) / DAY_MS);

/** 1 — понедельник, 7 — воскресенье. */
export const weekday = (day: Day) => new Date(utc(day)).getUTCDay() || 7;

export function dayRange(from: Day, to: Day): Day[] {
  const result: Day[] = [];
  for (let d = from; d <= to; d = addDays(d, 1)) result.push(d);
  return result;
}

/** Время этой даты; минуты отсчитываются от полуночи и могут выходить за сутки. */
export const at = (day: Day, minutes: number): Wall =>
  new Date(utc(day) + minutes * 60_000).toISOString().slice(0, 16);

export const wallMinutes = (wall: Wall) => Number(wall.slice(11, 13)) * 60 + Number(wall.slice(14, 16));

/** Разница показаний часов в минутах. */
export const minutesBetween = (from: Wall, to: Wall) =>
  Math.round((Date.parse(`${to}Z`) - Date.parse(`${from}Z`)) / 60_000);

export const shift = (wall: Wall, minutes: number): Wall =>
  new Date(Date.parse(`${wall}Z`) + minutes * 60_000).toISOString().slice(0, 16);

export function isTimeZone(zone: string): boolean {
  try {
    new Intl.DateTimeFormat("en", { timeZone: zone });
    return zone.length > 0;
  } catch {
    return false;
  }
}

/** Что показывают часы в поясе zone в момент instant. */
export function wallIn(zone: string, instant: Date): Wall {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-CA", {
      timeZone: zone,
      hourCycle: "h23",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
    })
      .formatToParts(instant)
      .map((p) => [p.type, p.value]),
  );
  return `${parts.year}-${parts.month}-${parts.day}T${parts.hour}:${parts.minute}`;
}

/** Игровой день момента: до конца дня (по умолчанию 04:00) ещё идёт вчера. */
export const gameDay = (wall: Wall, dayEndMinutes: number): Day => {
  const calendar = wall.slice(0, 10);
  return wallMinutes(wall) < dayEndMinutes ? addDays(calendar, -1) : calendar;
};

export const endOfDay = (day: Day, dayEndMinutes: number): Wall => at(addDays(day, 1), dayEndMinutes);

/** ISO-неделя: понедельник–воскресенье, год определяет её четверг. */
export interface Week {
  key: string;
  year: number;
  number: number;
  monday: Day;
  sunday: Day;
}

export function weekOf(day: Day): Week {
  const monday = addDays(day, 1 - weekday(day));
  const thursday = addDays(monday, 3);
  const year = yearOf(thursday);
  const number = Math.floor(daysBetween(makeDay(year, 1, 1), thursday) / 7) + 1;
  return { key: `${year}-W${pad(number)}`, year, number, monday, sunday: addDays(monday, 6) };
}

export function parseWeek(key: string): Week {
  const match = /^(\d{4})-W(\d{2})$/.exec(key);
  if (!match) throw new Error(`Неверная неделя: ${key}`);
  // 4 января всегда лежит в первой ISO-неделе.
  const first = weekOf(makeDay(Number(match[1]), 1, 4)).monday;
  return weekOf(addDays(first, 7 * (Number(match[2]) - 1)));
}

/** Месяц — это ключ «2026-12». */
export type Month = string;
export const monthKey = (day: Day): Month => day.slice(0, 7);
export const monthFirst = (month: Month): Day => `${month}-01`;
export const monthLast = (month: Month): Day =>
  makeDay(Number(month.slice(0, 4)), Number(month.slice(5, 7)) + 1, 0);
export const previousMonth = (month: Month): Month => monthKey(addDays(monthFirst(month), -1));
export const monthDays = (month: Month) => dayRange(monthFirst(month), monthLast(month));

/** Недели, которые пересекают месяц; крайние могут выходить за него. */
export function monthWeeks(month: Month): Week[] {
  const result: Week[] = [];
  for (let w = weekOf(monthFirst(month)); w.monday <= monthLast(month); w = weekOf(addDays(w.monday, 7))) {
    result.push(w);
  }
  return result;
}
