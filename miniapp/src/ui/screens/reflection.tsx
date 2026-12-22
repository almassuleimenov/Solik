"use client";

import { useState } from "react";
import { formatMonth, formatNumber } from "@/domain/format";
import { periodStats } from "@/domain/stats";
import { addDays, dayRange, monthDays, parseWeek, previousMonth, weekOf } from "@/domain/time";
import { Button, Row, ScreenBar, Section } from "../parts";
import { useUi, useWorld } from "../store";
import { haptic } from "../telegram";
import { inCurrency, StatsBlock } from "./history";

/** Период: «2026-W52» — неделя, «2026-12» — месяц. */
function describe(period: string) {
  if (!period.includes("W")) {
    return {
      title: `Итоги: ${formatMonth(period)}`, days: monthDays(period), before: monthDays(previousMonth(period)),
      previous: "прошлым месяцем", next: "в следующем месяце",
    };
  }
  const week = parseWeek(period);
  const last = weekOf(addDays(week.monday, -7));
  return {
    title: `Итоги недели ${week.number}`, days: dayRange(week.monday, week.sunday),
    before: dayRange(last.monday, last.sunday), previous: "прошлой неделей", next: "на следующей неделе",
  };
}

const signed = (delta: number, format: (n: number) => string) =>
  `${delta > 0 ? "+" : delta < 0 ? "−" : ""}${format(Math.abs(delta))}`;

/** Три вопроса с автоматической сводкой над ними. */
export function ReflectionScreen({ period }: { period: string }) {
  const { act, back, notify, world } = useUi();
  const info = describe(period);
  const now = periodStats(world, info.days);
  const before = periodStats(world, info.before);
  const saved = world.reflections.get(period);
  const [wentWell, setWell] = useState(saved?.wentWell ?? "");
  const [wentWrong, setWrong] = useState(saved?.wentWrong ?? "");
  const [change, setChange] = useState(saved?.change ?? "");
  const questions = [
    ["Что получилось?", wentWell, setWell],
    ["Что не получилось и почему?", wentWrong, setWrong],
    [`Что я меняю ${info.next}?`, change, setChange],
  ] as const;

  const save = async () => {
    if (questions.every(([, text]) => !text.trim())) return notify("Ответь хотя бы на один вопрос.");
    if (!(await act({ type: "saveReflection", period, wentWell, wentWrong, change })).ok) return;
    haptic("done");
    back();
  };
  return (
    <>
      <ScreenBar title={info.title} />
      <StatsBlock stats={now} />
      {before.days.length > 0 && (
        <Section title={`В сравнении с ${info.previous}`}>
          <div className="stack g8">
            <p className="between">XP<span className="data">{signed(now.xp - before.xp, formatNumber)}</span></p>
            <p className="between">
              Закрытые дни<span className="data">{signed(now.completed - before.completed, formatNumber)}</span>
            </p>
            {(now.incomeKzt > 0 || before.incomeKzt > 0) && (
              <p className="between">
                Доход<span className="data">{signed(now.incomeKzt - before.incomeKzt, (n) => inCurrency(world, n))}</span>
              </p>
            )}
          </div>
        </Section>
      )}
      {questions.map(([question, text, set]) => (
        <Section key={question} title={question}>
          <div className="field">
            <textarea aria-label={question} rows={3} maxLength={4000} value={text} onChange={(e) => set(e.target.value)} />
          </div>
        </Section>
      ))}
      <div style={{ marginTop: 24 }}><Button onClick={save}>Сохранить итоги</Button></div>
    </>
  );
}

/** Сохранённые ответы в экранах недели и месяца. */
export function ReflectionPreview({ period }: { period: string }) {
  const { push } = useUi();
  const saved = useWorld().reflections.get(period);
  const open = () => push({ name: "reflection", period });
  if (!saved) return <Row title="Подвести итоги" onClick={open} />;
  const answers = [["Получилось", saved.wentWell], ["Не получилось", saved.wentWrong], ["Меняю", saved.change]] as const;
  return (
    <div className="stack g12">
      {answers.map(([title, text]) => text && (
        <div key={title}><p className="small">{title}</p><p className="pre">{text}</p></div>
      ))}
      <Row title="Изменить" onClick={open} />
    </div>
  );
}
