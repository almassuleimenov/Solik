import { ITEM } from "./catalog";
import { daysBetween, makeDay, monthOf, yearOf, type Day } from "./time";
import { incomeKzt, totalOf, type BossRow, type World } from "./world";

/** Откуда берётся прогресс босса. accumulated: копится за срок цели. */
export const BOSS_METRICS = [
  { id: "manual", label: "Вручную", unit: "", accumulated: false },
  { id: "cf_rating", label: "Рейтинг Codeforces", unit: "рейтинг", accumulated: false },
  { id: "income", label: "Доход", unit: "KZT", accumulated: true },
  { id: "solved", label: "Решённые задачи", unit: "задач", accumulated: true },
  { id: "korean", label: "Часы корейского", unit: "ч", accumulated: true },
  { id: "english", label: "Часы английского", unit: "ч", accumulated: true },
  { id: "study", label: "Часы учёбы", unit: "ч", accumulated: true },
  { id: "focus", label: "Часы над проектами", unit: "ч", accumulated: true },
  { id: "run", label: "Километры бега", unit: "км", accumulated: true },
  { id: "level", label: "Уровень Игрока", unit: "ур.", accumulated: false },
] as const;
export type BossMetricId = (typeof BOSS_METRICS)[number]["id"];
export const metricById = (id: string) => BOSS_METRICS.find((m) => m.id === id) ?? BOSS_METRICS[0];

/** Чем дольше цель, тем больше награда. */
export const BOSS_PERIODS = [
  { id: "month", label: "Месяц", months: 1, reward: 500 },
  { id: "quarter", label: "Квартал", months: 3, reward: 1500 },
  { id: "year", label: "Год", months: 12, reward: 5000 },
] as const;
export type BossPeriodId = (typeof BOSS_PERIODS)[number]["id"];
export const periodById = (id: string) => BOSS_PERIODS.find((p) => p.id === id) ?? BOSS_PERIODS[0];

/** Первый и последний день календарного периода, в который попадает день. */
export function periodBounds(id: string, day: Day): { first: Day; last: Day } {
  const { months } = periodById(id);
  const firstMonth = Math.floor((monthOf(day) - 1) / months) * months + 1;
  return { first: makeDay(yearOf(day), firstMonth, 1), last: makeDay(yearOf(day), firstMonth + months, 0) };
}

export interface BossProgress {
  boss: BossRow;
  value: number;
  status: "active" | "defeated" | "escaped";
  daysLeft: number;
  fraction: number;
  isReached: boolean;
}

function valueOf(boss: BossRow, world: World): number {
  const total = (item: string) => totalOf(world, item, boss.startDate, boss.deadline);
  switch (metricById(boss.metric).id) {
    case "manual": return boss.manualValue;
    case "cf_rating": return world.settings.cfRating ?? boss.startValue;
    case "income": return incomeKzt(world, boss.startDate, boss.deadline);
    case "solved": return total(ITEM.solved);
    case "korean": return total(ITEM.korean) / 60;
    case "english": return total(ITEM.english) / 60;
    case "study": return total(ITEM.studyMinutes) / 60;
    case "focus": return total(ITEM.focusMinutes) / 60;
    case "run": return total(ITEM.runKm);
    case "level": return world.game.level;
  }
}

export function bossProgress(boss: BossRow, world: World): BossProgress {
  const value = valueOf(boss, world);
  const isReached = value >= boss.targetValue;
  const span = boss.targetValue - boss.startValue;
  return {
    boss,
    value,
    isReached,
    status: boss.defeatedOn ? "defeated" : world.today > boss.deadline ? "escaped" : "active",
    daysLeft: Math.max(0, daysBetween(world.today, boss.deadline)),
    fraction: span <= 0 ? (isReached ? 1 : 0) : Math.min(1, Math.max(0, (value - boss.startValue) / span)),
  };
}
