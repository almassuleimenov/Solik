import { CATEGORY_IDS, BEDTIME_UNIT, type CategoryId } from "./catalog";
import type { Day } from "./time";

/**
 * Правила игры как чистая функция: история дней на входе, состояние на выходе.
 *
 * XP, стрик и штрафы нигде не хранятся. Поэтому правка прошлого дня, импорт
 * копии или поздняя синхронизация не могут рассинхронизировать их с данными.
 */

/** Весь баланс опыта. Изменение чисел меняет и прошлый прогресс. */
export const RULES = {
  /** XP за закрытую категорию при весе 1. */
  categoryBase: 100,
  fullDayBonus: 100,
  /** Предел бонуса сверх нормы как доля базы категории. */
  maxOverflowShare: 0.5,
  penaltyBase: 100,
  /** Кривая уровня: base + growth × (n − 1)^power. */
  levelBase: 200,
  levelGrowth: 55,
  levelPower: 1.2,
  maxLevel: 100,
} as const;

/** Бонус насыщается: две нормы дают 32% базы, десять — не больше 50%. */
export const overflowBonus = (base: number, overflow: number) =>
  overflow <= 0 ? 0 : Math.round(base * RULES.maxOverflowShare * (1 - Math.exp(-overflow)));

/** Штраф растёт с каждым пропуском подряд, но не бесконечно. */
export const penaltyFor = (misses: number) => RULES.penaltyBase * Math.min(3, Math.max(1, misses));

export const RANKS = [
  { label: "E", short: "E", minLevel: 1 },
  { label: "D", short: "D", minLevel: 10 },
  { label: "C", short: "C", minLevel: 25 },
  { label: "B", short: "B", minLevel: 40 },
  { label: "A", short: "A", minLevel: 55 },
  { label: "S", short: "S", minLevel: 75 },
  { label: "National Level", short: "NL", minLevel: 95 },
] as const;
export type Rank = (typeof RANKS)[number];
export const rankFor = (level: number): Rank => RANKS.findLast((r) => level >= r.minLevel) ?? RANKS[0];

export const xpToNext = (level: number) =>
  level >= RULES.maxLevel
    ? 0
    : Math.round(RULES.levelBase + RULES.levelGrowth * (level - 1) ** RULES.levelPower);

export interface LevelProgress {
  level: number;
  xpInto: number;
  /** 0 на максимальном уровне. */
  xpNeeded: number;
  fraction: number;
}

export function progressFor(totalXp: number): LevelProgress {
  let level = 1;
  let rest = Math.max(0, totalXp);
  while (level < RULES.maxLevel && rest >= xpToNext(level)) {
    rest -= xpToNext(level);
    level++;
  }
  const xpNeeded = xpToNext(level);
  return { level, xpInto: rest, xpNeeded, fraction: xpNeeded === 0 ? 1 : rest / xpNeeded };
}

/** Норма пункта в том виде, в каком она действовала в конкретный день. */
export interface Norm {
  itemId: string;
  categoryId: CategoryId;
  name: string;
  unit: string;
  target: number;
  xpWeight: number;
  anyItem: boolean;
  sort: number;
}

export interface DayInput {
  day: Day;
  norms: Norm[];
  /** Сделано за день по пунктам. Для сна — время отбоя в минутах от полудня. */
  amounts: Record<string, number>;
  isRest: boolean;
}

export interface ItemResult {
  norm: Norm;
  /** null: записей нет. */
  amount: number | null;
  /** 1 — норма выполнена, больше 1 — сделано сверх неё. */
  ratio: number;
  isDone: boolean;
}

export interface CategoryResult {
  id: CategoryId;
  items: ItemResult[];
  anyItem: boolean;
  xp: number;
  isDone: boolean;
  /** Доля выполнения от 0 до 1. */
  completion: number;
}

/** Штрафной квест: норма пункта и ещё половина сверху. */
export interface Penalty {
  norm: Norm;
  required: number;
  amount: number;
  /** День, за который назначен штраф. */
  failedDay: Day;
  isDone: boolean;
}

export interface DayResult {
  day: Day;
  isRest: boolean;
  /** День ещё идёт: провалить его пока нельзя. */
  isOpen: boolean;
  categories: CategoryResult[];
  fullDayXp: number;
  bossXp: number;
  /** Списанный штраф, положительное число. */
  penaltyXp: number;
  xp: number;
  penalty: Penalty | null;
  /** Стрик после этого дня. */
  streak: number;
  /** Пропущено дней подряд, считая этот. */
  misses: number;
  isComplete: boolean;
  isFailed: boolean;
  doneCount: number;
  completion: number;
}

export interface Game {
  days: Map<Day, DayResult>;
  totalXp: number;
  progress: LevelProgress;
  level: number;
  rank: Rank;
  categoryXp: Record<CategoryId, number>;
  streak: number;
  bestStreak: number;
  completedDays: number;
}

// Допуск нужен для сумм вроде 0.1 + 0.2 км.
const EPS = 1e-9;
const sum = (list: number[]) => list.reduce((a, b) => a + b, 0);
const average = (list: number[]) => (list.length ? sum(list) / list.length : 0);

function minBy<T>(list: T[], key: (item: T) => number): T | undefined {
  let best: T | undefined;
  for (const item of list) if (best === undefined || key(item) < key(best)) best = item;
  return best;
}

export function evaluateItem(norm: Norm, amount: number | null): ItemResult {
  let ratio = 0;
  if (amount !== null) {
    if (norm.unit === BEDTIME_UNIT) ratio = amount <= norm.target ? 1 : 0;
    else ratio = norm.target <= 0 ? 1 : amount / norm.target;
  }
  return { norm, amount, ratio, isDone: ratio >= 1 - EPS };
}

function evaluateCategory(id: CategoryId, norms: Norm[], amounts: Record<string, number>): CategoryResult {
  const items = norms
    .toSorted((a, b) => a.sort - b.sort)
    .map((norm) => evaluateItem(norm, amounts[norm.itemId] ?? null));
  const { xpWeight, anyItem } = norms[0]!;
  const base = RULES.categoryBase * xpWeight;
  const done = items.filter((i) => i.isDone).length;
  const isDone = anyItem ? done > 0 : done === items.length;

  // Каждый закрытый пункт даёт свою долю базы: 2 упражнения из 3 — это не ноль.
  const share = anyItem ? (done > 0 ? 1 : 0) : done / items.length;

  // Бонус только у закрытой категории, иначе выгодно забить на часть норм.
  const overflows = items.filter((i) => i.norm.unit !== BEDTIME_UNIT).map((i) => Math.max(0, i.ratio - 1));
  const bonus =
    isDone && overflows.length ? overflowBonus(base, anyItem ? Math.max(...overflows) : average(overflows)) : 0;

  const ratios = items.map((i) => Math.min(1, Math.max(0, i.ratio)));
  return {
    id,
    items,
    anyItem,
    xp: Math.round(base * share) + bonus,
    isDone,
    completion: anyItem ? Math.max(...ratios) : average(ratios),
  };
}

/** Норма плюс 50%. Штучные единицы округляются вверх, километры — нет. */
export const penaltyTarget = (norm: Norm) => {
  const raw = norm.target * 1.5;
  return norm.unit === "км" ? raw : Math.ceil(raw - EPS);
};

interface Pending {
  norm: Norm;
  failedDay: Day;
}

/**
 * Штраф назначается за самый проваленный пункт. Сон «переделать» нельзя,
 * поэтому если провален только он, штраф уходит в первую из остальных.
 */
function assignPenalty(day: Day, categories: CategoryResult[]): Pending | null {
  const actionable = categories.filter((c) => c.id !== "vit");
  const category = minBy(actionable.filter((c) => !c.isDone), (c) => c.completion) ?? actionable[0];
  const item = category && minBy(category.items.filter((i) => i.norm.target > 0), (i) => i.ratio);
  return item ? { norm: item.norm, failedDay: day } : null;
}

function penaltyOn(pending: Pending, input: DayInput): Penalty {
  // Если норма за ночь изменилась, штраф считается от сегодняшней.
  const norm = input.norms.find((n) => n.itemId === pending.norm.itemId) ?? pending.norm;
  const required = penaltyTarget(norm);
  const amount = input.amounts[norm.itemId] ?? 0;
  return { norm, required, amount, failedDay: pending.failedDay, isDone: amount >= required - EPS };
}

/** inputs — дни подряд от первого до today; более поздние не учитываются. */
export function replay(inputs: DayInput[], today: Day, bossRewards: ReadonlyMap<Day, number> = new Map()): Game {
  const days = new Map<Day, DayResult>();
  const categoryXp = Object.fromEntries(CATEGORY_IDS.map((id) => [id, 0])) as Record<CategoryId, number>;
  let totalXp = 0;
  let streak = 0;
  let bestStreak = 0;
  let misses = 0;
  let completedDays = 0;
  let pending: Pending | null = null;

  const ordered = inputs.filter((i) => i.day <= today).toSorted((a, b) => (a.day < b.day ? -1 : 1));
  for (const input of ordered) {
    const isOpen = input.day === today;
    const categories = CATEGORY_IDS.flatMap((id) => {
      const norms = input.norms.filter((n) => n.categoryId === id);
      return norms.length ? [evaluateCategory(id, norms, input.amounts)] : [];
    });
    const isComplete = categories.length > 0 && categories.every((c) => c.isDone);
    const bossXp = bossRewards.get(input.day) ?? 0;
    // Отдых замораживает стрик; долг по штрафу переходит на завтра.
    const counts = !input.isRest && categories.length > 0;

    const questXp = counts ? sum(categories.map((c) => c.xp)) : 0;
    const fullDayXp = counts && isComplete ? RULES.fullDayBonus : 0;
    totalXp += questXp + fullDayXp + bossXp;

    let penalty: Penalty | null = null;
    let penaltyXp = 0;
    if (counts) {
      penalty = pending && penaltyOn(pending, input);
      for (const c of categories) categoryXp[c.id] += c.xp;
      if (isComplete) {
        streak++;
        completedDays++;
        misses = 0;
        bestStreak = Math.max(bestStreak, streak);
      } else if (!isOpen) {
        streak = 0;
        misses++;
      }
      if (!isOpen) {
        if (penalty && !penalty.isDone) {
          // Штраф съедает опыт внутри уровня, но сам уровень не отнимает.
          penaltyXp = Math.min(penaltyFor(misses), progressFor(totalXp).xpInto);
          totalXp -= penaltyXp;
        }
        pending = isComplete ? null : assignPenalty(input.day, categories);
      }
    }

    days.set(input.day, {
      day: input.day,
      isRest: input.isRest,
      isOpen,
      categories,
      fullDayXp,
      bossXp,
      penaltyXp,
      xp: questXp + fullDayXp + bossXp - penaltyXp,
      penalty,
      streak,
      misses,
      isComplete,
      isFailed: counts && !isOpen && !isComplete,
      doneCount: categories.filter((c) => c.isDone).length,
      completion: average(categories.map((c) => c.completion)),
    });
  }

  const progress = progressFor(totalXp);
  return {
    days,
    totalXp,
    progress,
    level: progress.level,
    rank: rankFor(progress.level),
    categoryXp,
    streak,
    bestStreak,
    completedDays,
  };
}

/** Стат растёт на единицу за каждые 100 XP своей категории. */
export const statOf = (game: Game, id: CategoryId) => 10 + Math.floor(game.categoryXp[id] / 100);
