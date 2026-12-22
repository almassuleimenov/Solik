import { BEDTIME_UNIT, minuteOfDayFromNoon } from "./catalog";
import { dateOf, type Day, type Month, type Week } from "./time";

const date = (day: Day, options: Intl.DateTimeFormatOptions) =>
  new Intl.DateTimeFormat("ru-RU", { ...options, timeZone: "UTC" }).format(new Date(`${day}T00:00Z`));
const capitalize = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);

/** 1 → «день», 3 → «дня», 5 → «дней». */
export function plural(value: number, one: string, few: string, many: string): string {
  const n = Math.trunc(Math.abs(value)) % 100;
  if (n >= 11 && n <= 14) return many;
  if (n % 10 === 1) return one;
  return n % 10 >= 2 && n % 10 <= 4 ? few : many;
}
export const countDays = (n: number) => `${n} ${plural(n, "день", "дня", "дней")}`;

const whole = new Intl.NumberFormat("ru-RU", { maximumFractionDigits: 0 });
const tenth = new Intl.NumberFormat("ru-RU", { maximumFractionDigits: 1 });
/** Без лишних нулей: 3; 2,5; 12 000. */
export const formatNumber = (n: number) => tenth.format(n);

export const formatMinutes = (m: number) =>
  `${String(Math.floor(m / 60)).padStart(2, "0")}:${String(m % 60).padStart(2, "0")}`;
export const parseMinutes = (s: string) => Number(s.slice(0, 2)) * 60 + Number(s.slice(3, 5));

export const formatAmount = (n: number, unit: string) =>
  unit === BEDTIME_UNIT ? formatMinutes(minuteOfDayFromNoon(Math.round(n))) : `${formatNumber(n)} ${unit}`.trim();

export function formatDuration(minutes: number): string {
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  if (hours === 0) return `${rest} мин`;
  return rest === 0 ? `${hours} ч` : `${hours} ч ${rest} мин`;
}

export function formatHours(minutes: number): string {
  if (minutes < 60) return `${minutes} мин`;
  const hours = Math.round(minutes / 60);
  return `${hours} ${plural(hours, "час", "часа", "часов")}`;
}

export const formatMoney = (value: number, currency: string) =>
  `${whole.format(value)} ${currency === "USD" ? "$" : currency === "KRW" ? "₩" : "₸"}`;

/** «Понедельник, 21 декабря». */
export const formatDayLong = (day: Day) => capitalize(date(day, { weekday: "long", day: "numeric", month: "long" }));
/** «21 дек.». */
export const formatDayShort = (day: Day) => date(day, { day: "numeric", month: "short" });
export const formatMonthName = (month: Month) => capitalize(date(`${month}-01`, { month: "long" }));
export const formatMonth = (month: Month) => `${formatMonthName(month)} ${month.slice(0, 4)}`;
export const WEEKDAYS = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"];

/** «21–27 декабря» или «28 дек. – 3 янв.». */
export const formatWeekRange = ({ monday, sunday }: Week) =>
  monday.slice(0, 7) === sunday.slice(0, 7)
    ? `${dateOf(monday)}–${date(sunday, { day: "numeric", month: "long" })}`
    : `${formatDayShort(monday)} – ${formatDayShort(sunday)}`;

/** Число из поля ввода: понимает запятую и пробелы-разделители. */
export function parseNumber(text: string): number | null {
  const clean = text.replace(/\s/g, "").replace(",", ".");
  if (!/^-?(\d+\.?\d*|\.\d+)$/.test(clean)) return null;
  const value = Number(clean);
  return Number.isFinite(value) ? value : null;
}
