import { BEDTIME_UNIT, categoryById, ITEM } from "./catalog";
import { describeEvent } from "./events";
import { formatAmount, formatHours, formatMinutes, formatNumber } from "./format";
import type { DayResult, Norm } from "./game";
import { addDays, at, endOfDay, minutesBetween, shift, weekday, weekOf, type Day, type Wall } from "./time";
import { bedtimeGoal, todayResult, type World } from "./world";

export type NotificationKind = "morning" | "evening" | "last" | "bedtime" | "weekly";

export interface Planned {
  /** «2026-03-02:evening»: по этому ключу сообщение уходит один раз. */
  key: string;
  day: Day;
  kind: NotificationKind;
  at: Wall;
  /** После этого момента сообщение уже бессмысленно и не отправляется. */
  until: Wall;
  title: string;
  body: string;
}

export interface QuickLog {
  itemId: string;
  amount: number;
  label: string;
}

const penaltyText = (r: DayResult) =>
  r.penalty ? `${r.penalty.norm.name}: ${formatAmount(r.penalty.required, r.penalty.norm.unit)}` : "";

/** Что случилось вчера: списанный XP и пропуски подряд. */
export function failureOf(world: World) {
  const yesterday = world.game.days.get(addDays(world.today, -1));
  if (!yesterday) return null;
  const penaltyIgnored = yesterday.penalty !== null && !yesterday.penalty.isDone && !yesterday.isRest;
  if (!yesterday.isFailed && !penaltyIgnored) return null;
  return { type: "failed", lostXp: yesterday.penaltyXp, penaltyIgnored, misses: yesterday.misses } as const;
}

/**
 * Расписание вокруг момента now. Сервер вызывает это каждую минуту и
 * отправляет то, что наступило; сообщения строятся по свежим данным, поэтому
 * закрытый квест сам отменяет напоминание.
 */
export function planNotifications(world: World, now: Wall): Planned[] {
  const { settings, today } = world;
  if (!settings.notificationsEnabled) return [];
  const result = todayResult(world);
  const names = result.categories.map((c) => categoryById(c.id).label).join(", ");
  const plan: Planned[] = [];
  const add = (day: Day, kind: NotificationKind, start: Wall, until: Wall, title: string, body: string) =>
    plan.push({ key: `${day}:${kind}`, day, kind, at: start, until, title: `[Система] ${title}`, body });

  const morning = (day: Day, title: string, body: string) => {
    const start = at(day, settings.morningMinutes);
    add(day, "morning", start, shift(start, 180), title, body);
  };
  if (!result.isRest && names) {
    if (result.penalty) {
      const failure = failureOf(world);
      const reason = failure ? `${describeEvent(failure).body}\n` : "";
      morning(today, "Назначен штрафной квест", `${reason}${penaltyText(result)}.\nСегодня: ${names}`);
    } else {
      morning(today, "Ежедневные квесты получены", `Сегодня: ${names}`);
    }
  }
  // Утро раньше конца дня (например, 03:00 при границе 04:00) наступает, пока идёт вчера.
  const tomorrow = addDays(today, 1);
  if (settings.morningMinutes < settings.dayEndMinutes && names && !world.dayRows.get(tomorrow)?.isRest) {
    morning(tomorrow, "Ежедневные квесты получены", `Сегодня: ${names}`);
  }

  const end = endOfDay(today, settings.dayEndMinutes);
  if (!result.isRest && !result.isComplete && names) {
    const left = result.categories
      .filter((c) => !c.isDone)
      .map((c) => categoryById(c.id).label)
      .join(", ");
    const last = shift(end, -60);
    // Вечер позже полуночи относится к концу этого же дня.
    const eveningDay = settings.eveningMinutes < settings.dayEndMinutes ? tomorrow : today;
    const evening = at(eveningDay, settings.eveningMinutes);
    const remaining = Math.max(0, minutesBetween(now > evening ? now : evening, end));
    add(today, "evening", evening, last, "Ежедневный квест не выполнен", `Осталось ${formatHours(remaining)}. Невыполнено: ${left}`);
    const minutes = minutesBetween(now > last ? now : last, end);
    add(
      today,
      "last",
      last,
      end,
      "Последнее предупреждение",
      `Через ${minutes > 55 ? "час" : `${minutes} мин`} день закроется, и завтра ждёт штраф. Невыполнено: ${left}`,
    );
  }

  const goal = bedtimeGoal(world);
  if (goal !== null) {
    // Отбой может прийтись уже на следующий игровой день, поэтому смотрим и вчера.
    for (const day of [addDays(today, -1), today]) {
      const bed = at(goal < 720 ? addDays(day, 1) : day, goal);
      add(day, "bedtime", shift(bed, -30), bed, "Пора спать", `Отбой в ${formatMinutes(goal)}`);
    }
  }

  if (weekday(today) === 7 && !world.reflections.has(weekOf(today).key)) {
    add(today, "weekly", at(today, settings.weeklyMinutes), end, "Неделя подходит к концу", "Подведи итоги: что получилось, что нет и что изменить");
  }
  return plan.sort((a, b) => (a.at < b.at ? -1 : a.at > b.at ? 1 : 0));
}

export const dueNotifications = (world: World, now: Wall) =>
  planNotifications(world, now).filter((n) => n.at <= now && now < n.until);

/** Ближайший момент, когда серверу снова есть что делать. */
export function nextWake(world: World, now: Wall): Wall {
  const times = planNotifications(world, now)
    .map((n) => n.at)
    .filter((t) => t > now);
  return [...times, endOfDay(world.today, world.settings.dayEndMinutes)].sort()[0]!;
}

const quick = (norm: Norm, amount: number): QuickLog => ({
  itemId: norm.itemId,
  // 0.1 + 0.2: лишние хвосты в кнопке не нужны.
  amount: Math.round(amount * 100) / 100,
  label: `${norm.name}: +${formatNumber(amount)} ${norm.unit}`,
});

/** Кнопки «закрыть норму одним нажатием» для незакрытых пунктов сегодняшнего дня. */
export function quickLogs(world: World): QuickLog[] {
  const result = todayResult(world);
  const logs = new Map<string, QuickLog>();
  if (result.isRest) return [];
  const manual = (norm: Norm) => norm.unit !== BEDTIME_UNIT && norm.itemId !== ITEM.solved;
  const { penalty } = result;
  if (penalty && !penalty.isDone && manual(penalty.norm)) {
    logs.set(penalty.norm.itemId, quick(penalty.norm, penalty.required - penalty.amount));
  }
  for (const category of result.categories) {
    if (category.isDone) continue;
    for (const { norm, amount, isDone } of category.items) {
      if (isDone || !manual(norm) || logs.has(norm.itemId)) continue;
      logs.set(norm.itemId, quick(norm, norm.target - (amount ?? 0)));
    }
  }
  return [...logs.values()].slice(0, 8);
}

/** Текст закреплённого сообщения: то, что раньше показывал виджет. */
export function statusText(world: World): string {
  const { game } = world;
  const result = todayResult(world);
  const left = result.categories.filter((c) => !c.isDone).map((c) => categoryById(c.id).label);
  const today = result.isRest
    ? "Сегодня отдых."
    : left.length === 0
      ? "День закрыт."
      : `Сегодня ${result.doneCount} из ${result.categories.length}. Осталось: ${left.join(", ")}.`;
  const lines = [`Уровень ${game.level} · ранг ${game.rank.label} · стрик ${game.streak}`, today];
  if (result.penalty && !result.penalty.isDone) lines.push(`Штраф: ${penaltyText(result)}.`);
  return lines.join("\n");
}
