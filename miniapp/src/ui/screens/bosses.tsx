"use client";

import { useState } from "react";
import {
  BOSS_METRICS, BOSS_PERIODS, bossProgress, metricById, periodBounds, periodById, type BossMetricId, type BossPeriodId,
  type BossProgress,
} from "@/domain/bosses";
import { countDays, formatAmount, formatDayShort, formatNumber, parseNumber } from "@/domain/format";
import { Button, Chips, DateRow, Field, Gauge, NUMERIC, Section } from "../parts";
import { useUi } from "../store";

export function BossCard({ progress, onClick }: { progress: BossProgress; onClick?: () => void }) {
  const { boss, status, value, fraction, daysLeft } = progress;
  const escaped = status === "escaped";
  const text =
    status === "active" ? `Осталось ${countDays(daysLeft)}` : escaped ? "Срок вышел" : `Повержен ${formatDayShort(boss.defeatedOn!)}`;
  const card = (
    <span className={`brackets stack g8 ${status === "active" ? "" : "faint"}`}>
      <strong className="heading">{boss.title}</strong>
      <Gauge ratio={fraction} span={1} height={20} label={`Прогресс: ${boss.title}`} tone={escaped ? "penalty dim" : ""} />
      <span className="between data">
        <span>{formatNumber(value)} / {formatAmount(boss.targetValue, boss.unit)}</span>
        <span>+{boss.rewardXp} XP</span>
      </span>
      <span className={escaped ? "small c-penalty" : "small"}>{text}{boss.rewardTitle && `, титул «${boss.rewardTitle}»`}</span>
    </span>
  );
  return onClick ? <button type="button" className="quest" style={{ padding: 0 }} onClick={onClick}>{card}</button> : card;
}

export function BossesScreen() {
  const { openSheet, world } = useUi();
  const all = world.bosses.map((b) => bossProgress(b, world));
  const active = all.filter((b) => b.status === "active").sort((a, b) => a.daysLeft - b.daysLeft);
  const past = all.filter((b) => b.status !== "active").sort((a, b) => (a.boss.deadline < b.boss.deadline ? 1 : -1));
  const card = (p: BossProgress) => (
    <BossCard key={p.boss.id} progress={p} onClick={() => openSheet(p.boss.title, <BossActions id={p.boss.id} />)} />
  );
  return (
    <div className="stack g16">
      <h1 className="display">Боссы</h1>
      <p className="small">
        {active.length
          ? "Сначала те, у кого меньше времени."
          : "Босс — большая цель на месяц, квартал или год. Победа даёт XP и титул."}
      </p>
      {active.map(card)}
      <Button onClick={() => openSheet("Новый босс", <BossForm />)}>Вызвать босса</Button>
      {past.length > 0 && <Section title="Прошлые"><div className="stack g16">{past.map(card)}</div></Section>}
    </div>
  );
}

function BossActions({ id }: { id: number }) {
  const { act, ask, closeSheet, world } = useUi();
  const boss = world.bosses.find((b) => b.id === id);
  const progress = boss && bossProgress(boss, world);
  const [text, setText] = useState(progress ? formatNumber(progress.value) : "");
  const [error, setError] = useState<string | null>(null);
  if (!progress) return null;
  const metric = metricById(progress.boss.metric);
  const { title, rewardXp } = progress.boss;
  const save = async () => {
    const value = parseNumber(text);
    if (value === null) return setError("Введи число");
    if ((await act({ type: "setBossValue", id, value })).ok) closeSheet();
  };
  const remove = async () => {
    const agreed = await ask({
      title: "Удалить босса?",
      body: progress.status === "defeated"
        ? `«${title}» исчезнет, а его ${rewardXp} XP будут списаны.`
        : `«${title}» исчезнет вместе с прогрессом.`,
      confirm: "Удалить босса",
      cancel: "Оставить",
      tone: "penalty",
    });
    if (agreed && (await act({ type: "deleteBoss", id })).ok) closeSheet();
  };
  return (
    <div className="stack g16">
      <BossCard progress={progress} />
      {metric.id !== "manual" && <p className="small">Прогресс считается сам: {metric.label.toLowerCase()}.</p>}
      {metric.id === "manual" && progress.status === "active" && (
        <>
          <Field label="Текущее значение" value={text} error={error} {...NUMERIC} onChange={(e) => { setText(e.target.value); setError(null); }} />
          <Button onClick={save}>Обновить прогресс</Button>
        </>
      )}
      <Button kind="danger" onClick={remove}>Удалить босса</Button>
    </div>
  );
}

function BossForm() {
  const { act, closeSheet, world } = useUi();
  const [title, setTitle] = useState("");
  const [metricId, setMetric] = useState<BossMetricId>("manual");
  const [target, setTarget] = useState("");
  const [start, setStart] = useState("");
  const [unit, setUnit] = useState("");
  const [period, setPeriod] = useState<BossPeriodId>("month");
  const [deadline, setDeadline] = useState(() => periodBounds("month", world.today).last);
  const [reward, setReward] = useState(String(periodById("month").reward));
  const [rewardTitle, setRewardTitle] = useState("");
  const [errors, setErrors] = useState<{ title?: string; target?: string }>({});
  const metric = metricById(metricId);
  const manual = metricId === "manual";

  const save = async () => {
    const targetValue = parseNumber(target);
    const startValue =
      manual ? (parseNumber(start) ?? 0)
      : metricId === "cf_rating" ? (world.settings.cfRating ?? 0)
      : metricId === "level" ? world.game.level
      : 0;
    const next = {
      title: title.trim() ? undefined : "Назови цель",
      target: targetValue === null ? "Введи число"
        : targetValue <= startValue ? `Цель должна быть больше ${formatNumber(startValue)}`
        : undefined,
    };
    setErrors(next);
    if (next.title || next.target || targetValue === null) return;
    const { ok } = await act({
      type: "createBoss", title, metric: metricId, unit, startValue, targetValue, period, deadline,
      rewardXp: reward ? Number(reward) : periodById(period).reward, rewardTitle,
    });
    if (ok) closeSheet();
  };
  return (
    <form className="stack g16" onSubmit={(e) => { e.preventDefault(); void save(); }}>
      <Field label="Цель" placeholder="IELTS 7.0" maxLength={120} value={title} error={errors.title} onChange={(e) => setTitle(e.target.value)} />
      <div className="stack g8">
        <p className="small">Откуда брать прогресс</p>
        <Chips label="Откуда брать прогресс" options={BOSS_METRICS} selected={metricId} onSelect={setMetric} />
        {metricId === "cf_rating" && !world.settings.cfHandle && (
          <p className="small c-penalty">Укажи хэндл Codeforces в настройках, иначе рейтинг не обновится.</p>
        )}
      </div>
      <div className={manual ? "pair" : undefined}>
        <Field
          label={metric.unit ? `Победа при, ${metric.unit}` : "Победа при"} value={target} error={errors.target} {...NUMERIC}
          onChange={(e) => setTarget(e.target.value)}
        />
        {manual && <Field label="Сейчас" value={start} {...NUMERIC} onChange={(e) => setStart(e.target.value)} />}
      </div>
      {manual && <Field label="Единица" placeholder="балл, страниц" maxLength={30} value={unit} onChange={(e) => setUnit(e.target.value)} />}
      <Chips
        label="Срок"
        options={BOSS_PERIODS}
        selected={period}
        onSelect={(id) => {
          setPeriod(id);
          setDeadline(periodBounds(id, world.today).last);
          setReward(String(periodById(id).reward));
        }}
      />
      <DateRow title="Дедлайн" day={deadline} min={world.today} onChange={setDeadline} />
      <div className="pair">
        <Field label="Награда, XP" value={reward} inputMode="numeric" maxLength={5} onChange={(e) => setReward(e.target.value.replace(/\D/g, ""))} />
        <Field label="Титул" value={rewardTitle} maxLength={60} onChange={(e) => setRewardTitle(e.target.value)} />
      </div>
      <Button onClick={save}>Вызвать босса</Button>
    </form>
  );
}
