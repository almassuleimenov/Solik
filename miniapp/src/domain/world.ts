import { BEDTIME_UNIT, ITEM, minutesAfterNoon, type CategoryId } from "./catalog";
import { replay, type Game, type Norm } from "./game";
import type { CURRENCIES, Settings } from "./settings";
import { wallMinutes, type Day, type Wall } from "./time";

export interface CategoryRow {
  id: CategoryId;
  enabled: boolean;
  xpWeight: number;
  /** true: достаточно любого пункта; false: нужны все. */
  anyItem: boolean;
  sort: number;
}
export interface ItemRow {
  id: string;
  categoryId: CategoryId;
  name: string;
  unit: string;
  target: number;
  enabled: boolean;
  archived: boolean;
  sort: number;
}
export interface EntryRow {
  id: number;
  date: Day;
  itemId: string;
  categoryId: CategoryId;
  amount: number;
  source: string;
  createdAt: string;
  externalId?: string;
  platform?: string;
  title?: string;
  url?: string;
  rating?: number;
  topic?: string;
  activity?: string;
  subjectId?: number;
  projectId?: number;
}
export interface IncomeRow {
  id: number;
  date: Day;
  /** Сотые доли валюты, чтобы не копить ошибки округления. */
  amountMinor: number;
  currency: (typeof CURRENCIES)[number];
  /** Курс на момент записи: старые суммы не плывут вместе с курсом. */
  rateToKzt: number;
  client: string;
  note: string;
}
export interface SleepRow {
  date: Day;
  bedAt: Wall;
  wakeAt: Wall;
  source: string;
}
export interface CatalogRow {
  id: number;
  name: string;
  archived: boolean;
}
export interface BossRow {
  id: number;
  title: string;
  metric: string;
  unit: string;
  startValue: number;
  targetValue: number;
  manualValue: number;
  period: string;
  startDate: Day;
  deadline: Day;
  rewardXp: number;
  rewardTitle: string;
  defeatedOn?: Day;
}
export interface TitleRow {
  id: string;
  name: string;
  description: string;
  unlockedOn: Day;
}
export interface ReflectionRow {
  period: string;
  wentWell: string;
  wentWrong: string;
  change: string;
}

/** Всё, что лежит в базе. В таком виде данные уходят на телефон. */
export interface Snapshot {
  today: Day;
  settings: Settings;
  categories: CategoryRow[];
  items: ItemRow[];
  days: { date: Day; isRest: boolean; note: string }[];
  /** Нормы почти не меняются: одинаковые наборы не повторяются. */
  normSets: Norm[][];
  normSetByDay: Record<Day, number>;
  entries: EntryRow[];
  incomes: IncomeRow[];
  sleeps: SleepRow[];
  subjects: CatalogRow[];
  projects: CatalogRow[];
  bosses: BossRow[];
  titles: TitleRow[];
  reflections: ReflectionRow[];
}

/** Срез данных вместе с посчитанной игрой. Экраны и бот читают только его. */
export interface World extends Omit<Snapshot, "reflections"> {
  dayRows: Map<Day, { isRest: boolean; note: string }>;
  entriesByDay: Map<Day, EntryRow[]>;
  incomesByDay: Map<Day, IncomeRow[]>;
  sleepByDay: Map<Day, SleepRow>;
  reflections: Map<string, ReflectionRow>;
  firstDay: Day;
  game: Game;
}

function groupByDate<T extends { date: Day }>(rows: T[]): Map<Day, T[]> {
  const result = new Map<Day, T[]>();
  for (const row of rows) {
    const list = result.get(row.date);
    if (list) list.push(row);
    else result.set(row.date, [row]);
  }
  return result;
}

/**
 * Отбой в минутах от полудня. Отбой между полуднем и 18:00 — это конец
 * бессонной ночи, а не «очень рано», поэтому он считается самым поздним.
 */
export function bedtimeAmount(bedAt: Wall): number {
  const minutes = minutesAfterNoon(wallMinutes(bedAt));
  return minutes < 360 ? minutes + 1440 : minutes;
}

export const incomeInKzt = (income: IncomeRow) => (income.amountMinor / 100) * income.rateToKzt;

export function buildWorld(snapshot: Snapshot): World {
  const entriesByDay = groupByDate(snapshot.entries);
  const sleepByDay = new Map(snapshot.sleeps.map((s) => [s.date, s]));
  const rewards = new Map<Day, number>();
  for (const boss of snapshot.bosses) {
    if (boss.defeatedOn) rewards.set(boss.defeatedOn, (rewards.get(boss.defeatedOn) ?? 0) + boss.rewardXp);
  }
  const game = replay(
    snapshot.days.map(({ date, isRest }) => {
      const amounts: Record<string, number> = {};
      for (const e of entriesByDay.get(date) ?? []) amounts[e.itemId] = (amounts[e.itemId] ?? 0) + e.amount;
      const sleep = sleepByDay.get(date);
      if (sleep) amounts[ITEM.bedtime] = bedtimeAmount(sleep.bedAt);
      const set = snapshot.normSetByDay[date];
      return { day: date, isRest, amounts, norms: set === undefined ? [] : (snapshot.normSets[set] ?? []) };
    }),
    snapshot.today,
    rewards,
  );
  return {
    ...snapshot,
    dayRows: new Map(snapshot.days.map((d) => [d.date, d])),
    entriesByDay,
    incomesByDay: groupByDate(snapshot.incomes),
    sleepByDay,
    reflections: new Map(snapshot.reflections.map((r) => [r.period, r])),
    firstDay: snapshot.days.reduce((min, d) => (d.date < min ? d.date : min), snapshot.today),
    game,
  };
}

const inRange = (day: Day, from?: Day, to?: Day) => (!from || day >= from) && (!to || day <= to);

export const totalOf = (world: World, itemId: string, from?: Day, to?: Day) =>
  world.entries.reduce((n, e) => (e.itemId === itemId && inRange(e.date, from, to) ? n + e.amount : n), 0);

export const incomeKzt = (world: World, from?: Day, to?: Day) =>
  world.incomes.reduce((n, i) => (inRange(i.date, from, to) ? n + incomeInKzt(i) : n), 0);

export const todayResult = (world: World) => world.game.days.get(world.today)!;

/** Цель сна на сегодня в минутах от полуночи; null, если сон выключен. */
export function bedtimeGoal(world: World): number | null {
  const norm = todayResult(world)
    .categories.flatMap((c) => c.items)
    .find((i) => i.norm.unit === BEDTIME_UNIT)?.norm;
  return norm ? (Math.round(norm.target) + 720) % 1440 : null;
}
