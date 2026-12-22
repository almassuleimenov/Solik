"use client";

import { CATEGORIES } from "@/domain/catalog";
import { countDays, formatDayShort, formatMonthName, formatNumber } from "@/domain/format";
import { statOf } from "@/domain/game";
import { monthFirst, monthKey, monthLast } from "@/domain/time";
import { TITLES, titleProgress } from "@/domain/titles";
import { incomeKzt } from "@/domain/world";
import { Button, Plain, RankBadge, Row, Section } from "../parts";
import { useUi, useWorld } from "../store";
import { inCurrency } from "./history";

export function Avatar({ size }: { size: number }) {
  const { avatarBase64, nickname } = useWorld().settings;
  return (
    <div className="avatar" style={{ width: size, height: size }}>
      {avatarBase64 ? (
        // Картинка уже сжата и лежит в базе: оптимизатор Next здесь не поможет.
        // eslint-disable-next-line @next/next/no-img-element
        <img src={`data:image/jpeg;base64,${avatarBase64}`} alt="Аватар" />
      ) : (
        <span aria-hidden>{[...nickname][0]?.toUpperCase() ?? "?"}</span>
      )}
    </div>
  );
}

export function PlayerScreen() {
  const { push, world } = useUi();
  const { game, settings, titles } = world;
  const month = monthKey(world.today);
  const stats = CATEGORIES.map((c) => ({ code: c.code, value: statOf(game, c.id) }));
  const top = Math.max(...stats.map((s) => s.value));
  const owned = new Set(titles.map((t) => t.id));
  const locked = TITLES.filter((t) => !owned.has(t.id))
    .map((t) => ({ ...t, progress: titleProgress(t, world) }))
    .sort((a, b) => b.progress - a.progress);
  return (
    <>
      <header style={{ display: "flex", alignItems: "center", gap: 16 }}>
        <Avatar size={64} />
        <div style={{ flex: 1, minWidth: 0 }}>
          <h1 className="title">{settings.nickname}</h1>
          <p className="small">{titles[0]?.name ?? "Титулов пока нет"}</p>
        </div>
        <RankBadge rank={game.rank} />
      </header>
      <p style={{ marginTop: 20 }}>
        Уровень {game.level}, ранг {game.rank.label}. Всего {formatNumber(game.totalXp)} XP, рекордный стрик{" "}
        {countDays(game.bestStreak)}.
      </p>
      <Section title="Статы">
        {/* Общая шкала: видно, какой стат отстаёт. */}
        {stats.map(({ code, value }) => (
          <div key={code} className="stat"><span className="data">{code}</span><Plain value={(value / top) * 0.999} /><strong>{value}</strong></div>
        ))}
      </Section>
      <Section title="Доход">
        <Row
          title={formatMonthName(month)}
          subtitle={settings.monthIncomeGoalKzt > 0 ? `Цель ${inCurrency(world, settings.monthIncomeGoalKzt)}` : "Цель не задана"}
          value={inCurrency(world, incomeKzt(world, monthFirst(month), monthLast(month)))}
          onClick={() => push({ name: "income" })}
        />
      </Section>
      <Section title="Титулы" aside={<span className="data">{titles.length}</span>}>
        {titles.map((t) => <Row key={t.id} title={t.name} subtitle={t.description} value={formatDayShort(t.unlockedOn)} />)}
        {locked.map((t) => (
          <Row key={t.id} title={t.name} subtitle={t.description} tone="c-muted" value={`${Math.floor(t.progress * 100)}%`} />
        ))}
      </Section>
      <div style={{ marginTop: 24 }}><Button kind="quiet" onClick={() => push({ name: "settings" })}>Настройки</Button></div>
    </>
  );
}
