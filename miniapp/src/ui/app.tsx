"use client";

import { useEffect, useRef, useState } from "react";
import { describeEvent } from "@/domain/events";
import { addDays, weekday, weekOf } from "@/domain/time";
import { Button, Icon, IconButton, useModal, type IconName } from "./parts";
import { BackupScreen } from "./screens/backup";
import { BossesScreen } from "./screens/bosses";
import { DayScreen, MonthScreen, WeekScreen, YearScreen } from "./screens/history";
import { IncomeScreen } from "./screens/income";
import { PlayerScreen } from "./screens/player";
import { ReflectionScreen } from "./screens/reflection";
import { CategoryScreen, SettingsScreen } from "./screens/settings";
import { TodayScreen } from "./screens/today";
import { Provider, useUi, type Screen, type WindowSpec } from "./store";
import { askToWrite, haptic, startWebApp, webApp } from "./telegram";

export function App() {
  useEffect(startWebApp, []);
  return <Provider fallback={Splash}><Shell /></Provider>;
}

const Splash = ({ error, retry }: { error: string | null; retry: () => void }) => (
  <main className="center">
    <p className="data c-system">[Система]</p>
    <p className="title" role="status">{error ?? "Загружаю данные Игрока"}</p>
    {error && <Button onClick={retry}>Повторить</Button>}
  </main>
);

const TABS: { label: string; icon: IconName; screen: () => React.ReactNode }[] = [
  { label: "Квесты", icon: "quests", screen: () => <TodayScreen /> },
  { label: "История", icon: "history", screen: () => <YearScreen /> },
  { label: "Боссы", icon: "bosses", screen: () => <BossesScreen /> },
  { label: "Игрок", icon: "player", screen: () => <PlayerScreen /> },
];

function renderScreen(screen: Screen) {
  switch (screen.name) {
    case "day": return <DayScreen day={screen.day} />;
    case "week": return <WeekScreen weekKey={screen.key} />;
    case "month": return <MonthScreen month={screen.key} />;
    case "reflection": return <ReflectionScreen period={screen.period} />;
    case "income": return <IncomeScreen />;
    case "settings": return <SettingsScreen />;
    case "category": return <CategoryScreen id={screen.id} />;
    case "backup": return <BackupScreen />;
  }
}

function Shell() {
  const { stack, back, push, sheet, closeSheet, world } = useUi();
  const [tab, setTab] = useState(0);

  // Кнопка «Подвести итоги» в чате открывает рефлексию сразу.
  const opened = useRef(false);
  useEffect(() => {
    if (opened.current) return;
    opened.current = true;
    if (new URLSearchParams(location.search).get("go") !== "week") return;
    const week = weekOf(world.today);
    const period = weekday(world.today) === 7 ? week.key : weekOf(addDays(week.monday, -1)).key;
    push({ name: "reflection", period });
  }, [push, world.today]);

  const depth = stack.length;
  const hasSheet = sheet !== null;
  useEffect(() => {
    const button = webApp()?.BackButton;
    if (!button || (!depth && !hasSheet)) return;
    const onBack = hasSheet ? closeSheet : back;
    button.onClick(onBack);
    button.show();
    return () => {
      button.offClick(onBack);
      button.hide();
    };
  }, [depth, hasSheet, back, closeSheet]);

  return (
    <div className="app">
      <main className="stage">
        {TABS.map((t, i) => (
          <div key={t.label} className="layer" inert={i !== tab || depth > 0}>{t.screen()}</div>
        ))}
        {stack.map((screen, i) => (
          <div key={`${i}:${JSON.stringify(screen)}`} className="layer" inert={i !== depth - 1}>{renderScreen(screen)}</div>
        ))}
      </main>
      {depth === 0 && (
        <nav className="tabs" aria-label="Разделы">
          {TABS.map((t, i) => (
            <button
              key={t.label}
              type="button"
              className="tab"
              aria-current={i === tab ? "page" : undefined}
              onClick={() => {
                if (i !== tab) haptic("tap");
                setTab(i);
              }}
            >
              <Icon name={t.icon} size={24} />
              {t.label}
            </button>
          ))}
        </nav>
      )}
      {sheet && <Sheet key={sheet.title} title={sheet.title} onClose={closeSheet}>{sheet.content}</Sheet>}
      <Windows />
      {!sheet && <Toast />}
    </div>
  );
}

function Sheet({ title, onClose, children }: { title: string; onClose: () => void; children: React.ReactNode }) {
  const modal = useModal(onClose);
  return (
    // Нажатие на затемнение приходит на сам dialog, а не на его содержимое.
    <dialog className="sheet" aria-label={title} {...modal} onClick={(e) => {
      if (e.target === e.currentTarget && e.clientY < e.currentTarget.getBoundingClientRect().top) onClose();
    }}>
      <header>
        <h2 className="heading">{title}</h2>
        <IconButton name="close" label="Закрыть" onClick={onClose} />
      </header>
      {children}
      {/* Вне открытого dialog ничего нельзя нажать, поэтому тост живёт внутри. */}
      <Toast />
    </dialog>
  );
}

function Toast() {
  const { toast } = useUi();
  return (
    <div role="status">
      {toast && (
        <div className="toast">
          <span>{toast.text}</span>
          {toast.action && <button type="button" onClick={toast.action.run}>{toast.action.label}</button>}
        </div>
      )}
    </div>
  );
}

/** Окна по одному: приветствие, вопрос, затем события Системы. */
function Windows() {
  const { world, events, question, act, notify } = useUi();
  if (!world.settings.welcomed) {
    return (
      <SystemWindow
        title="Система выбрала тебя"
        body="Каждый день Система выдаёт квесты. Закрывай все, и стрик растёт. Пропустишь день, получишь штрафной квест. Напоминания придут от бота: разреши ему писать."
        onAnswer={async () => {
          const allowed = await askToWrite();
          const name = webApp()?.initDataUnsafe.user?.first_name?.trim().slice(0, 40);
          await act({
            type: "updateSettings",
            patch: { welcomed: true, ...(name && world.settings.nickname === "Игрок" ? { nickname: name } : {}) },
          });
          if (!allowed) notify("Бот не сможет напоминать. Нажми «Старт» в чате с ним, чтобы разрешить.");
        }}
      />
    );
  }
  if (question) return <SystemWindow key={question.title} {...question} onAnswer={question.resolve} />;
  const next = events[0];
  if (!next) return null;
  return (
    <SystemWindow
      key={next.id}
      {...describeEvent(next.event)}
      tone={next.event.type === "failed" ? "penalty" : "victory"}
      onAnswer={() => act({ type: "ackEvents", ids: [next.id] })}
    />
  );
}

/** Окно Системы: раскрывается из горизонтальной линии. Только для событий и решений. */
function SystemWindow({ title, body, confirm = "Принять", cancel, tone = "neutral", onAnswer }: WindowSpec & {
  onAnswer: (ok: boolean) => unknown;
}) {
  const modal = useModal(() => cancel && onAnswer(false));
  useEffect(() => {
    if (tone !== "neutral") haptic("event");
  }, [tone]);
  const penalty = tone === "penalty";
  return (
    <dialog className={`window ${tone}`} aria-label={title} {...modal}>
      <div className={`brackets stack g12 ${penalty ? "penalty" : "system"}`}>
        <p className={`data ${penalty ? "c-penalty" : "c-system"}`}>[Система]</p>
        <h2 className="title">{title}</h2>
        <p className="pre">{body}</p>
        <div className="stack g8" style={{ marginTop: 12 }}>
          <Button kind={penalty ? "danger" : ""} onClick={() => onAnswer(true)}>{confirm}</Button>
          {cancel && <Button kind="quiet" onClick={() => onAnswer(false)}>{cancel}</Button>}
        </div>
      </div>
    </dialog>
  );
}
