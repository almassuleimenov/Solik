"use client";

import { useState } from "react";
import { bossProgress } from "@/domain/bosses";
import { CATEGORIES } from "@/domain/catalog";
import {
  countDays, formatAmount, formatDayLong, formatDuration, formatMoney, formatMonth, formatMonthName, formatNumber,
  formatWeekRange, WEEKDAYS,
} from "@/domain/format";
import type { DayResult } from "@/domain/game";
import { rateToKzt } from "@/domain/settings";
import { periodStats, type PeriodStats } from "@/domain/stats";
import {
  addDays, dateOf, dayRange, daysBetween, makeDay, monthDays, monthFirst, monthKey, monthLast, monthWeeks, parseWeek,
  weekOf, yearOf, type Day, type Month,
} from "@/domain/time";
import type { World } from "@/domain/world";
import { IconButton, Plain, Row, ScreenBar, Section } from "../parts";
import { useUi, useWorld } from "../store";
import { BossCard } from "./bosses";
import { EntryList } from "./log";
import { ReflectionPreview } from "./reflection";
import { NoteField, QuestList } from "./today";

/** Цвет дня на карте: чем полнее день, тем плотнее вода. */
function dayColor(r: DayResult | undefined): string {
  if (!r) return "var(--surface)";
  if (r.isRest) return "var(--line-strong)";
  if (r.isComplete) return "var(--system)";
  if (r.completion === 0) return r.isFailed ? "rgb(from var(--penalty) r g b / 0.45)" : "var(--slate)";
  return `rgb(from var(--water) r g b / ${(0.35 + r.completion * 0.65).toFixed(2)})`;
}

function dayStatus(r: DayResult | undefined): string {
  if (!r) return "нет данных";
  if (r.isRest) return "отдых";
  if (r.isComplete) return "закрыт";
  return `${r.isOpen ? "идёт" : "не закрыт"}, ${r.doneCount} из ${r.categories.length}`;
}

export const inCurrency = ({ settings }: World, kzt: number) =>
  formatMoney(kzt / rateToKzt(settings, settings.currency), settings.currency);

function DayCell({ day, faded }: { day: Day; faded?: boolean }) {
  const { push, world } = useUi();
  const r = world.game.days.get(day);
  const classes = ["day", day === world.today && "today", faded && "faded", !r ? "none" : r.isComplete && !r.isRest && "done"];
  return (
    <button
      type="button"
      className={classes.filter(Boolean).join(" ")}
      style={{ background: dayColor(r) }}
      aria-label={`${formatDayLong(day)}, ${dayStatus(r)}`}
      disabled={!r}
      onClick={() => push({ name: "day", day })}
    >
      {dateOf(day)}{r?.isRest && "·"}
    </button>
  );
}

/** Итоги периода: XP, выполнение по категориям и суммы. */
export function StatsBlock({ stats }: { stats: PeriodStats }) {
  const world = useWorld();
  const totals: [string, string][] = world.items.flatMap((item): [string, string][] => {
    const total = stats.totals[item.id];
    if (!total) return [];
    return [[item.name, item.unit === "мин" ? formatDuration(Math.round(total)) : formatAmount(total, item.unit)]];
  });
  if (stats.incomeKzt > 0) totals.push(["Доход", inCurrency(world, stats.incomeKzt)]);
  if (stats.averageSleep !== null) totals.push(["Сон в среднем", formatDuration(stats.averageSleep)]);
  return (
    <div className="stack g16" style={{ marginTop: 24 }}>
      <div className="stack g4">
        <p className="display">{formatNumber(stats.xp)} XP</p>
        <p className="small">Закрыто {countDays(stats.completed)}, пропущено {stats.failed}, отдых {stats.rest}</p>
      </div>
      {CATEGORIES.map(({ id, label }) => {
        const value = stats.completion[id];
        if (value === undefined) return null;
        return (
          <div key={id} className="stack g4">
            <p className="between">{label}<span className="data">{Math.round(value * 100)}%</span></p>
            <Plain value={value} />
          </div>
        );
      })}
      {totals.length > 0 && (
        <div className="stack g8">
          {totals.map(([name, value]) => <p key={name} className="between">{name}<span className="data">{value}</span></p>)}
        </div>
      )}
    </div>
  );
}

/** Год: тепловая карта всех дней, итоги и двенадцать месяцев. */
export function YearScreen() {
  const { push, world } = useUi();
  const current = yearOf(world.today);
  const [chosen, setYear] = useState<number | null>(null);
  const year = chosen ?? current;
  const open = (month: Month) => push({ name: "month", key: month });
  return (
    <>
      <header className="between" style={{ alignItems: "center", marginBottom: 12 }}>
        <IconButton name="left" label="Предыдущий год" disabled={year <= yearOf(world.firstDay)} onClick={() => setYear(year - 1)} />
        <h1 className="title">{year}</h1>
        <IconButton name="right" label="Следующий год" disabled={year >= current} onClick={() => setYear(year + 1)} />
      </header>
      <Heatmap year={year} onMonth={open} />
      <StatsBlock stats={periodStats(world, dayRange(makeDay(year, 1, 1), makeDay(year, 12, 31)))} />
      <Section title="Месяцы">
        {Array.from({ length: 12 }, (_, i) => monthKey(makeDay(year, i + 1, 1))).map((month) => {
          const stats = periodStats(world, monthDays(month));
          const lived = stats.days.length > 0;
          return (
            <Row
              key={month}
              title={formatMonthName(month)}
              tone={lived ? "" : "c-muted"}
              subtitle={lived && `Закрыто ${countDays(stats.completed)}`}
              value={lived ? `${formatNumber(stats.xp)} XP` : undefined}
              onClick={lived ? () => open(month) : undefined}
            />
          );
        })}
      </Section>
    </>
  );
}

/** Недели — столбцы, дни недели — строки. Нажатие открывает месяц. */
function Heatmap({ year, onMonth }: { year: number; onMonth: (month: Month) => void }) {
  const { game } = useWorld();
  const first = makeDay(year, 1, 1);
  const last = makeDay(year, 12, 31);
  const start = weekOf(first).monday;
  const weeks = Math.floor(daysBetween(start, last) / 7) + 1;
  return (
    <svg
      className="heat"
      viewBox={`0 0 ${weeks} 7`}
      role="img"
      aria-label={`Карта дней за ${year} год. Подробности в списке месяцев ниже`}
      onClick={(e) => {
        const box = e.currentTarget.getBoundingClientRect();
        const week = Math.min(weeks - 1, Math.floor(((e.clientX - box.left) / box.width) * weeks));
        const day = addDays(start, week * 7 + 3);
        onMonth(monthKey(day < first ? first : day > last ? last : day));
      }}
    >
      {dayRange(first, last).map((day) => {
        const i = daysBetween(start, day);
        return (
          <rect key={day} x={Math.floor(i / 7)} y={i % 7} width={0.82} height={0.82} style={{ fill: dayColor(game.days.get(day)) }} />
        );
      })}
    </svg>
  );
}

export function MonthScreen({ month }: { month: Month }) {
  const { push, world } = useUi();
  const bosses = world.bosses.filter((b) => b.startDate <= monthLast(month) && b.deadline >= monthFirst(month));
  return (
    <>
      <ScreenBar title={formatMonth(month)} />
      <div className="days month">
        <span />
        {WEEKDAYS.map((name) => <span key={name} className="data c-muted">{name}</span>)}
        {monthWeeks(month).map((week) => [
          <button
            key={week.key}
            type="button"
            className="week-link data"
            aria-label={`Неделя ${week.number}`}
            onClick={() => push({ name: "week", key: week.key })}
          >
            Н{week.number}
          </button>,
          ...dayRange(week.monday, week.sunday).map((day) => <DayCell key={day} day={day} faded={monthKey(day) !== month} />),
        ])}
      </div>
      <StatsBlock stats={periodStats(world, monthDays(month))} />
      {bosses.length > 0 && (
        <Section title="Боссы">
          <div className="stack g16">{bosses.map((b) => <BossCard key={b.id} progress={bossProgress(b, world)} />)}</div>
        </Section>
      )}
      <Section title="Итоги месяца"><ReflectionPreview period={month} /></Section>
    </>
  );
}

export function WeekScreen({ weekKey }: { weekKey: string }) {
  const world = useWorld();
  const week = parseWeek(weekKey);
  const days = dayRange(week.monday, week.sunday);
  return (
    <>
      <ScreenBar title={`Неделя ${week.number}`} />
      <p className="small" style={{ marginBottom: 12 }}>{formatWeekRange(week)}</p>
      <div className="days">
        {WEEKDAYS.map((name) => <span key={name} className="data c-muted">{name}</span>)}
        {days.map((day) => <DayCell key={day} day={day} />)}
      </div>
      <StatsBlock stats={periodStats(world, days)} />
      <Section title="Рефлексия"><ReflectionPreview period={weekKey} /></Section>
    </>
  );
}

/** Любой прожитый день. Забытое можно дописать: XP и стрик пересчитаются. */
export function DayScreen({ day }: { day: Day }) {
  const r = useWorld().game.days.get(day);
  const summary = r && [
    `День ${dayStatus(r)}.`,
    r.fullDayXp > 0 && `Бонус за полный день ${r.fullDayXp} XP.`,
    r.bossXp > 0 && `Награда за босса ${r.bossXp} XP.`,
    r.penalty && (r.penalty.isDone
      ? "Штраф отработан."
      : `Штраф: ${r.penalty.norm.name}, ${formatAmount(r.penalty.required, r.penalty.norm.unit)}.`),
    r.penaltyXp > 0 && `Списано ${r.penaltyXp} XP.`,
  ].filter(Boolean).join(" ");
  return (
    <>
      <ScreenBar title={formatDayLong(day)} />
      {r && (
        <div className="stack g4">
          <p className="display">{formatNumber(r.xp)} XP</p>
          <p className="small">{summary}</p>
        </div>
      )}
      <QuestList day={day} />
      <EntryList day={day} />
      <NoteField day={day} />
    </>
  );
}
