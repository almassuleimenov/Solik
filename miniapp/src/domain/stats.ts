import { CATEGORY_IDS, type CategoryId } from "./catalog";
import type { DayResult } from "./game";
import { minutesBetween, type Day } from "./time";
import { incomeInKzt, type World } from "./world";

/** Итоги набора дней: недели, месяца, года. Считаются при каждом показе. */
export interface PeriodStats {
  /** Прожитые дни периода по порядку. */
  days: DayResult[];
  xp: number;
  completed: number;
  failed: number;
  rest: number;
  /** Средняя доля выполнения категории за активные дни. */
  completion: Partial<Record<CategoryId, number>>;
  totals: Record<string, number>;
  incomeKzt: number;
  averageSleep: number | null;
}

export function periodStats(world: World, range: Day[]): PeriodStats {
  const days = range.flatMap((d) => world.game.days.get(d) ?? []);
  const active = days.filter((d) => !d.isRest && d.categories.length > 0);
  const totals: Record<string, number> = {};
  const sleep: number[] = [];
  let income = 0;
  for (const day of range) {
    for (const e of world.entriesByDay.get(day) ?? []) totals[e.itemId] = (totals[e.itemId] ?? 0) + e.amount;
    for (const i of world.incomesByDay.get(day) ?? []) income += incomeInKzt(i);
    const night = world.sleepByDay.get(day);
    if (night) sleep.push(minutesBetween(night.bedAt, night.wakeAt));
  }
  const completion: PeriodStats["completion"] = {};
  for (const id of CATEGORY_IDS) {
    const values = active.flatMap((d) => d.categories.filter((c) => c.id === id).map((c) => c.completion));
    if (values.length) completion[id] = values.reduce((a, b) => a + b, 0) / values.length;
  }
  return {
    days,
    xp: days.reduce((n, d) => n + d.xp, 0),
    completed: active.filter((d) => d.isComplete).length,
    failed: days.filter((d) => d.isFailed).length,
    rest: days.filter((d) => d.isRest).length,
    completion,
    totals,
    incomeKzt: income,
    averageSleep: sleep.length ? Math.round(sleep.reduce((a, b) => a + b, 0) / sleep.length) : null,
  };
}
