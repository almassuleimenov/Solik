"use client";

import { useEffect, useRef, useState } from "react";
import { BEDTIME_UNIT, categoryById } from "@/domain/catalog";
import {
  countDays, formatAmount, formatDayLong, formatDayShort, formatDuration, formatMonthName, formatNumber,
} from "@/domain/format";
import type { CategoryResult, ItemResult, Penalty } from "@/domain/game";
import { addDays, endOfDay, minutesBetween, monthKey, monthLast, previousMonth, weekday, weekOf, type Day } from "@/domain/time";
import { todayResult } from "@/domain/world";
import { Button, Gauge, Icon, RankBadge, Rolling, Row, Section } from "../parts";
import { useUi, useWall, useWorld } from "../store";
import { LogForm, logTitle } from "./log";

export function TodayScreen() {
  const world = useWorld();
  const result = todayResult(world);
  return (
    <>
      <LevelHeader />
      <DayStatus />
      <ReflectionPrompts />
      {result.penalty && <PenaltyCard penalty={result.penalty} />}
      {result.isRest && (
        <p style={{ marginTop: 24 }}>Сегодня день отдыха. Стрик сохранится, XP за квесты не начисляется.</p>
      )}
      <QuestList day={world.today} />
      <NoteField key={world.today} day={world.today} />
      <RestRows />
    </>
  );
}

function LevelHeader() {
  const { game, today } = useWorld();
  const { progress } = game;
  const xp = game.days.get(today)!.xp;
  return (
    <header className="stack" style={{ gap: 6 }}>
      <div className="head" style={{ marginBottom: 10 }}>
        <h1 className="display">Уровень {progress.level}</h1>
        <RankBadge rank={game.rank} />
      </div>
      <Gauge ratio={progress.fraction} span={1} height={28} label="Опыт до следующего уровня" />
      <div className="between data">
        {progress.xpNeeded === 0 ? (
          <span>{formatNumber(game.totalXp)} XP, предел достигнут</span>
        ) : (
          <span><Rolling value={progress.xpInto} /> / {formatNumber(progress.xpNeeded)} XP</span>
        )}
        <span className="c-system">{xp >= 0 && "+"}{formatNumber(xp)} сегодня</span>
      </div>
    </header>
  );
}

function DayStatus() {
  const { game, today, settings } = useWorld();
  const wall = useWall();
  const left = Math.max(0, minutesBetween(wall, endOfDay(today, settings.dayEndMinutes)));
  return (
    <div style={{ marginTop: 20 }}>
      <p className="strong">{formatDayLong(today)}</p>
      <p className="small">
        {game.days.get(today)!.isComplete ? "День закрыт" : `До конца дня ${formatDuration(left)}`}. Стрик{" "}
        {countDays(game.streak)}, рекорд {game.bestStreak}.
      </p>
    </div>
  );
}

function ReflectionPrompts() {
  const { push, world } = useUi();
  const { today, firstDay, reflections } = world;
  const week = weekOf(today);
  const lastWeek = weekOf(addDays(week.monday, -1));
  const lastMonth = previousMonth(monthKey(today));
  const due: { title: string; period: string }[] = [];
  if (lastWeek.sunday >= firstDay && !reflections.has(lastWeek.key)) {
    due.push({ title: `Неделя ${lastWeek.number} ждёт итогов`, period: lastWeek.key });
  } else if (weekday(today) === 7 && !reflections.has(week.key)) {
    due.push({ title: "Подведи итоги недели", period: week.key });
  }
  if (monthLast(lastMonth) >= firstDay && !reflections.has(lastMonth)) {
    due.push({ title: `${formatMonthName(lastMonth)} ждёт итогов`, period: lastMonth });
  }
  if (!due.length) return null;
  return (
    <div style={{ marginTop: 16 }}>
      {due.map(({ title, period }) => (
        <Row key={period} title={title} tone="c-system" onClick={() => push({ name: "reflection", period })} />
      ))}
    </div>
  );
}

function PenaltyCard({ penalty }: { penalty: Penalty }) {
  const { openSheet, world } = useUi();
  const { norm, required, amount, isDone, failedDay } = penalty;
  return (
    <section className={`brackets stack g12 ${isDone ? "" : "penalty"}`} style={{ marginTop: 24 }}>
      <div className="stack g4">
        <h2 className={`heading ${isDone ? "" : "c-penalty"}`}>{isDone ? "Штраф отработан" : "Штрафной квест"}</h2>
        <p>
          {norm.name}: {formatAmount(required, norm.unit)} за сегодня. Причина: пропуск {formatDayShort(failedDay)}
        </p>
      </div>
      <Gauge ratio={amount / required} label="Штрафной квест" tone={isDone ? "" : "penalty"} />
      {!isDone && (
        <Button kind="danger" onClick={() => openSheet(logTitle(norm), <LogForm day={world.today} norm={norm} />)}>
          Записать
        </Button>
      )}
    </section>
  );
}

/** Квесты одного дня. Нажатие на пункт открывает запись. */
export function QuestList({ day }: { day: Day }) {
  const categories = useWorld().game.days.get(day)?.categories ?? [];
  if (!categories.length) {
    return <p style={{ marginTop: 32 }}>Все категории выключены. Включи нужные в настройках Игрока.</p>;
  }
  return categories.map((c) => <CategoryBlock key={c.id} day={day} result={c} />);
}

function CategoryBlock({ day, result }: { day: Day; result: CategoryResult }) {
  const { label, code } = categoryById(result.id);
  return (
    <Section
      title={label}
      aside={
        result.isDone ? (
          <span className="data c-system" style={{ display: "flex", gap: 6 }}>
            +{result.xp} XP <Icon name="check" size={18} /><span className="sr">выполнено</span>
          </span>
        ) : (
          <span className="data c-muted">{code}</span>
        )
      }
    >
      {result.anyItem && result.items.length > 1 && !result.isDone && <p className="small">Достаточно одного пункта</p>}
      {result.items.map((item) => <QuestRow key={item.norm.itemId} day={day} item={item} muted={result.isDone} />)}
    </Section>
  );
}

function QuestRow({ day, item, muted }: { day: Day; item: ItemResult; muted: boolean }) {
  const { openSheet, world } = useUi();
  const { norm } = item;
  const isBed = norm.unit === BEDTIME_UNIT;
  const sleep = world.sleepByDay.get(day);
  return (
    <button type="button" className="quest" onClick={() => openSheet(logTitle(norm), <LogForm day={day} norm={norm} />)}>
      <span className="between" style={isBed ? { marginBottom: 0 } : undefined}>
        <span>{isBed ? `Лечь до ${formatAmount(norm.target, norm.unit)}` : norm.name}</span>
        <span className="data">
          {isBed
            ? sleep ? `отбой в ${sleep.bedAt.slice(11)}` : "не записан"
            : `${formatNumber(item.amount ?? 0)} / ${formatAmount(norm.target, norm.unit)}`}
        </span>
        <span className={muted ? "c-muted" : "c-system"}><Icon name="plus" /></span>
      </span>
      {!isBed && <Gauge ratio={item.ratio} label={norm.name} />}
    </button>
  );
}

/** Заметка сохраняется сама: после паузы в наборе и при уходе с поля. */
export function NoteField({ day }: { day: Day }) {
  const { act, world } = useUi();
  const saved = world.dayRows.get(day)?.note ?? "";
  const [draft, setDraft] = useState<string | null>(null);
  const latest = useRef({ draft, saved });
  useEffect(() => {
    latest.current = { draft, saved };
  });
  const save = () => {
    const { draft: text, saved: known } = latest.current;
    if (text !== null && text.trim() !== known) void act({ type: "setNote", day, note: text.trim() });
  };
  const saveRef = useRef(save);
  useEffect(() => {
    saveRef.current = save;
  });
  useEffect(() => {
    if (draft === null) return;
    const timer = setTimeout(() => saveRef.current(), 800);
    return () => clearTimeout(timer);
  }, [draft]);
  // Экран закрыли раньше, чем сработала пауза.
  useEffect(() => () => saveRef.current(), []);
  return (
    <Section title="Заметка дня">
      <div className="field">
        <textarea
          aria-label="Заметка дня"
          rows={2}
          maxLength={500}
          placeholder="Что получилось сегодня, мысль дня"
          value={draft ?? saved}
          onChange={(e) => setDraft(e.target.value)}
          onBlur={() => {
            save();
            setDraft(null);
          }}
        />
      </div>
    </Section>
  );
}

function RestRows() {
  const { act, ask, world } = useUi();
  const limit = world.settings.restDaysPerWeek;
  const set = async (day: Day, rest: boolean) => {
    const agreed = !rest || (await ask({
      title: `Отдых: ${formatDayShort(day)}`,
      body: `Стрик сохранится, но XP за этот день не будет. Лимит: ${countDays(limit)} в неделю.`,
      confirm: "Отдыхать",
      cancel: "Отмена",
    }));
    if (agreed) await act({ type: "setRest", day, rest });
  };
  const days = [[world.today, "сегодня"], [addDays(world.today, 1), "завтра"]] as const;
  return (
    <div style={{ marginTop: 24 }}>
      {days.map(([day, word]) => {
        const rest = world.dayRows.get(day)?.isRest ?? false;
        return <Row key={day} title={rest ? `Отменить отдых ${word}` : `Отдыхать ${word}`} onClick={() => void set(day, !rest)} />;
      })}
    </div>
  );
}
