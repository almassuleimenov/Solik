"use client";

import { useState } from "react";
import { BEDTIME_UNIT, ITEM } from "@/domain/catalog";
import { formatAmount, formatDayShort, formatDuration, formatMinutes, formatNumber, parseNumber } from "@/domain/format";
import type { Norm } from "@/domain/game";
import { addDays, at, minutesBetween, wallMinutes, type Day } from "@/domain/time";
import type { EntryRow, World } from "@/domain/world";
import { Button, Chips, Field, IconButton, NUMERIC, Row, same, Section, TimeRow } from "../parts";
import { useUi, useWall } from "../store";
import { haptic, openUrl } from "../telegram";

export const logTitle = (norm: Norm) => (norm.unit === BEDTIME_UNIT ? "Сон" : norm.name);

export function LogForm({ day, norm }: { day: Day; norm: Norm }) {
  if (norm.unit === BEDTIME_UNIT) return <SleepForm day={day} />;
  if (norm.itemId === ITEM.solved) return <ProblemForm day={day} />;
  return <AmountForm day={day} norm={norm} />;
}

const PRESETS: Record<string, number[]> = { мин: [15, 25, 45, 60], км: [1, 2, 3, 5], шт: [1, 2, 3], шагов: [1000, 3000, 5000] };
const LANGUAGE = ["Слова", "Грамматика", "Аудирование", "Говорение"];

function AmountForm({ day, norm }: { day: Day; norm: Norm }) {
  const { act, closeSheet, world } = useUi();
  const [text, setText] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [activity, setActivity] = useState<string>();
  const [subjectId, setSubject] = useState<number>();
  const [projectId, setProject] = useState<number>();
  const activities =
    norm.itemId === ITEM.korean ? [...LANGUAGE, "TOPIK"] : norm.itemId === ITEM.english ? [...LANGUAGE, "IELTS"] : [];
  const live = (rows: World["subjects"]) => rows.filter((r) => !r.archived).map((r) => ({ id: r.id, label: r.name }));
  const subjects = norm.categoryId === "int" ? live(world.subjects) : [];
  const projects = norm.itemId === ITEM.focusMinutes ? live(world.projects) : [];

  // «Остаток»: ровно столько, сколько не хватает до нормы или штрафа.
  const result = world.game.days.get(day);
  const penalty = result?.penalty?.norm.itemId === norm.itemId ? result.penalty : null;
  const done = result?.categories.flatMap((c) => c.items).find((i) => i.norm.itemId === norm.itemId)?.amount ?? 0;
  const left = Math.round(((penalty?.required ?? norm.target) - done) * 100) / 100;
  const presets = [...new Set([...(left > 0 ? [left] : []), ...(PRESETS[norm.unit] ?? [5, 10, 20, 30])])].slice(0, 5);

  const save = async () => {
    const amount = parseNumber(text);
    if (amount === null || amount <= 0) {
      setError("Введи число больше нуля");
      return;
    }
    haptic("done");
    closeSheet();
    await act({ type: "addEntry", day, itemId: norm.itemId, amount, activity, subjectId, projectId });
  };
  return (
    <form className="stack g16" onSubmit={(e) => { e.preventDefault(); void save(); }}>
      <Field
        big autoFocus label={`Сколько, ${norm.unit}`} value={text} error={error} {...NUMERIC}
        onChange={(e) => { setText(e.target.value); setError(null); }}
      />
      <Chips
        label="Готовые значения"
        options={presets.map((n) => ({ id: n, label: n === left ? `Остаток ${formatNumber(n)}` : formatNumber(n) }))}
        selected={parseNumber(text)}
        onSelect={(n) => { setText(formatNumber(n)); setError(null); }}
      />
      {activities.length > 0 && (
        <Group title="Тип занятия">
          <Chips label="Тип занятия" options={same(activities)} selected={activity} onSelect={(v) => setActivity(v === activity ? undefined : v)} />
        </Group>
      )}
      {subjects.length > 0 && (
        <Group title="Предмет">
          <Chips label="Предмет" options={subjects} selected={subjectId} onSelect={(v) => setSubject(v === subjectId ? undefined : v)} />
        </Group>
      )}
      {projects.length > 0 && (
        <Group title="Проект">
          <Chips label="Проект" options={projects} selected={projectId} onSelect={(v) => setProject(v === projectId ? undefined : v)} />
        </Group>
      )}
      <Button onClick={save}>Записать</Button>
      <EntryList day={day} itemId={norm.itemId} />
    </form>
  );
}

const Group = ({ title, children }: { title: string; children: React.ReactNode }) => (
  <div className="stack g8"><p className="small">{title}</p>{children}</div>
);

function ProblemForm({ day }: { day: Day }) {
  const { act, closeSheet } = useUi();
  const [platform, setPlatform] = useState("Codeforces");
  const [name, setName] = useState("");
  const [rating, setRating] = useState("");
  const [topic, setTopic] = useState("");
  const save = async () => {
    const text = name.trim();
    const isUrl = /^https?:\/\//i.test(text);
    const { ok } = await act({
      type: "addProblem", day, platform, title: isUrl ? "" : text, url: isUrl ? text : "",
      rating: rating ? Number(rating) : undefined, topic: topic.trim(),
    });
    if (!ok) return;
    haptic("done");
    closeSheet();
  };
  return (
    <form className="stack g16" onSubmit={(e) => { e.preventDefault(); void save(); }}>
      <Chips label="Платформа" options={same(["Codeforces", "AtCoder", "LeetCode", "Другое"])} selected={platform} onSelect={setPlatform} />
      <Field label="Название или ссылка" value={name} maxLength={300} autoCapitalize="none" autoCorrect="off" onChange={(e) => setName(e.target.value)} />
      <div className="pair">
        <Field label="Рейтинг" value={rating} inputMode="numeric" maxLength={4} onChange={(e) => setRating(e.target.value.replace(/\D/g, ""))} />
        <Field label="Тема" value={topic} maxLength={100} onChange={(e) => setTopic(e.target.value)} />
      </div>
      <Button onClick={save}>Засчитать задачу</Button>
      <EntryList day={day} itemId={ITEM.solved} />
    </form>
  );
}

/** Сон ночи, закончившейся утром этого дня. */
function SleepForm({ day }: { day: Day }) {
  const { act, closeSheet, notify, world } = useUi();
  const now = useWall();
  const isToday = day === world.today;
  const known = world.sleepByDay.get(day);
  const pending = isToday ? world.settings.pendingBedAt : null;
  const [bed, setBed] = useState(() => (known ? wallMinutes(known.bedAt) : pending ? wallMinutes(pending) : 0));
  const [wake, setWake] = useState(() => (known ? wallMinutes(known.wakeAt) : pending ? wallMinutes(now) : 480));
  // Отбой позже подъёма по часам — значит, лёг накануне.
  const bedAt = at(bed < wake ? day : addDays(day, -1), bed);
  const wakeAt = at(day, wake);
  const length = minutesBetween(bedAt, wakeAt);
  const save = async () => {
    if (!(await act({ type: "logSleep", bedAt, wakeAt })).ok) return;
    haptic("done");
    closeSheet();
  };
  const sleepNow = async () => {
    if (!(await act({ type: "goToBed" })).ok) return;
    closeSheet();
    notify(`Отбой в ${now.slice(11)}. Утром отметь подъём.`);
  };
  return (
    <div className="stack g16">
      <p className="small">Ночь на {formatDayShort(day)}, сон засчитывается в день пробуждения.</p>
      <div>
        <TimeRow title="Отбой" minutes={bed} onChange={setBed} />
        <TimeRow title="Подъём" minutes={wake} onChange={setWake} />
      </div>
      <p className="title">{formatDuration(length)}</p>
      <div className="stack g8">
        <Button onClick={save} disabled={length <= 0}>Записать сон</Button>
        {isToday && <Button kind="quiet" onClick={sleepNow}>Ложусь спать сейчас</Button>}
      </div>
      {known && (
        <Row
          title={`Удалить запись: ${formatMinutes(wallMinutes(known.bedAt))}–${formatMinutes(wallMinutes(known.wakeAt))}`}
          tone="c-penalty"
          onClick={() => { closeSheet(); void act({ type: "deleteSleep", day }); }}
        />
      )}
    </div>
  );
}

const SOURCES: Record<string, string> = { codeforces: "Codeforces", health: "Health" };

function describeEntry(world: World, entry: EntryRow) {
  const item = world.items.find((i) => i.id === entry.itemId);
  const title =
    entry.title ?? entry.platform ?? `${item?.name ?? "Запись"}: ${formatAmount(entry.amount, item?.unit ?? "")}`;
  const details = [
    entry.activity,
    world.subjects.find((s) => s.id === entry.subjectId)?.name,
    world.projects.find((p) => p.id === entry.projectId)?.name,
    entry.rating && `рейтинг ${entry.rating}`,
    entry.topic,
    SOURCES[entry.source] ?? "вручную",
  ];
  return { title, details: details.filter(Boolean).join(", ") };
}

/** Записи дня с источником и удалением. */
export function EntryList({ day, itemId }: { day: Day; itemId?: string }) {
  const { act, notify, world } = useUi();
  const entries = (world.entriesByDay.get(day) ?? []).filter((e) => !itemId || e.itemId === itemId);
  if (!entries.length) return null;
  const remove = async (entry: EntryRow) => {
    if (!(await act({ type: "deleteEntry", id: entry.id })).ok) return;
    notify("Запись удалена", { label: "Вернуть", run: () => void act({ type: "restoreEntry", entry }) });
  };
  return (
    <Section title="Записано">
      {entries.map((entry) => {
        const { title, details } = describeEntry(world, entry);
        const { url } = entry;
        return (
          <Row
            key={entry.id}
            title={title}
            subtitle={details}
            onClick={url ? () => openUrl(url) : undefined}
            // У ещё не сохранённой записи нет номера в базе.
            trailing={entry.id > 0 && <IconButton name="close" label={`Удалить запись: ${title}`} onClick={() => void remove(entry)} />}
          />
        );
      })}
    </Section>
  );
}
