"use client";

import { useEffect, useId, useRef, useState, type CSSProperties, type InputHTMLAttributes, type ReactNode } from "react";
import { formatMinutes, formatNumber, parseMinutes, parseNumber } from "@/domain/format";
import type { Rank } from "@/domain/game";
import { haptic, webApp } from "./telegram";
import { useUi } from "./store";

const ICONS = {
  quests: "M4 6l1.5 1.5L8 5M4 12l1.5 1.5L8 11M4 18l1.5 1.5L8 17M11 6.5h9M11 12.5h9M11 18.5h9",
  history: "M4 5h16v15H4zM4 10h16M9.5 10v10M15 10v10",
  bosses: "M6 21V4h12l-3 4 3 4H6",
  player: "M12 11a4 4 0 100-8 4 4 0 000 8zM4 21c0-4 3.5-6.5 8-6.5s8 2.5 8 6.5",
  plus: "M12 5v14M5 12h14",
  check: "M5 12.5l4.5 4.5L19 7.5",
  close: "M6 6l12 12M18 6L6 18",
  left: "M15 5l-7 7 7 7",
  right: "M9 5l7 7-7 7",
};
export type IconName = keyof typeof ICONS;
export const Icon = ({ name, size = 20 }: { name: IconName; size?: number }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.5" aria-hidden>
    <path d={ICONS[name]} />
  </svg>
);

/**
 * Рейка: водомерная шкала с делениями и риской нормы. Ширина — span норм,
 * поэтому сделанное сверх нормы видно справа от риски.
 */
export function Gauge({ ratio, label, span = 4 / 3, height = 14, tone = "" }: {
  ratio: number;
  label: string;
  span?: number;
  height?: number;
  tone?: "" | "penalty" | "penalty dim";
}) {
  const level = Math.min(1, Math.max(0, ratio / span)) * 100;
  return (
    <div
      className={`gauge ${tone}`}
      role="img"
      aria-label={`${label}: ${Math.round(ratio * 100)}%`}
      style={{ "--h": `${height}px` } as CSSProperties}
    >
      <div className="gauge-bar">
        <div className="gauge-fill" style={{ transform: `translateX(${level - 100}%)` }} />
      </div>
      {span > 1 && <div className="gauge-norm" style={{ transform: `translateX(${100 / span}%)` }} />}
    </div>
  );
}

/** Тонкая полоса без нормы: доля от целого. */
export const Plain = ({ value }: { value: number }) => (
  <div className={value >= 1 ? "plain full" : "plain"} aria-hidden>
    <div style={{ transform: `scaleX(${Math.min(1, Math.max(0, value))})` }} />
  </div>
);

const DIGITS = "0123456789";
/** Цифры прокручиваются до нового значения; остальное стоит на месте. */
export function Rolling({ value }: { value: number }) {
  const text = formatNumber(value);
  return (
    <span>
      <span className="sr">{text}</span>
      <span className="roll" aria-hidden>
        {[...text].map((char, i) => {
          const digit = DIGITS.indexOf(char);
          // Ключ от конца числа: единицы остаются единицами, когда число растёт.
          const key = text.length - i;
          return (
            <span key={key}>
              {digit < 0 ? (
                <i>{char}</i>
              ) : (
                <i style={{ transform: `translateY(${-digit * 1.4}em)`, transitionDelay: `${(key - 1) * 45}ms` }}>
                  {[...DIGITS].map((d) => <span key={d} style={{ display: "block" }}>{d}</span>)}
                </i>
              )}
            </span>
          );
        })}
      </span>
    </span>
  );
}

/** Кнопка сама не даёт нажать себя дважды, пока действие идёт. */
export function Button({ children, onClick, kind = "", disabled }: {
  children: ReactNode;
  onClick: () => unknown;
  kind?: "" | "quiet" | "danger";
  disabled?: boolean;
}) {
  const [busy, setBusy] = useState(false);
  return (
    <button
      type="button"
      className={`button ${kind}`}
      disabled={disabled || busy}
      onClick={async () => {
        setBusy(true);
        try {
          await onClick();
        } finally {
          setBusy(false);
        }
      }}
    >
      {children}
    </button>
  );
}

export const IconButton = ({ name, label, onClick, disabled }: {
  name: IconName;
  label: string;
  onClick: () => void;
  disabled?: boolean;
}) => (
  <button type="button" className="icon" aria-label={label} onClick={onClick} disabled={disabled}>
    <Icon name={name} />
  </button>
);

export const Section = ({ title, aside, children }: { title: string; aside?: ReactNode; children?: ReactNode }) => (
  <section className="section">
    <div className="between">
      <h2 className="heading">{title}</h2>
      {aside}
    </div>
    {children}
  </section>
);

export function Row({ title, subtitle, value, onClick, trailing, tone = "" }: {
  title: ReactNode;
  subtitle?: ReactNode;
  value?: ReactNode;
  onClick?: () => void;
  trailing?: ReactNode;
  tone?: "" | "c-muted" | "c-system" | "c-penalty";
}) {
  const content = (
    <>
      <span>
        <span className={tone}>{title}</span>
        {subtitle && <span className="small" style={{ display: "block" }}>{subtitle}</span>}
      </span>
      {value !== undefined && <span className="data">{value}</span>}
      {onClick && !trailing && <span className="c-muted"><Icon name="right" size={16} /></span>}
    </>
  );
  return (
    <div className="row">
      {onClick ? (
        <button type="button" className="row-main" onClick={onClick}>{content}</button>
      ) : (
        <div className="row-main">{content}</div>
      )}
      {trailing}
    </div>
  );
}

export const Switch = ({ checked, label, onChange }: {
  checked: boolean;
  label: string;
  onChange: (value: boolean) => void;
}) => (
  <button
    type="button"
    role="switch"
    className="switch"
    aria-checked={checked}
    aria-label={label}
    onClick={() => {
      haptic("tap");
      onChange(!checked);
    }}
  />
);

/** Время через системный выбор. Сохраняется, когда выбор закончен. */
export function TimeRow({ title, subtitle, minutes, onChange }: {
  title: string;
  subtitle?: string;
  minutes: number;
  onChange: (minutes: number) => void;
}) {
  const [draft, setDraft] = useState<string | null>(null);
  const saved = formatMinutes(minutes);
  return (
    <Row
      title={title}
      subtitle={subtitle}
      trailing={
        <input
          type="time"
          className="row-input"
          aria-label={title}
          value={draft ?? saved}
          onChange={(e) => setDraft(e.target.value)}
          onBlur={() => {
            // Барабан iOS шлёт change на каждый поворот, поэтому пишем на blur.
            if (draft && draft !== saved) onChange(parseMinutes(draft));
            setDraft(null);
          }}
        />
      }
    />
  );
}

export const DateRow = ({ title, day, min, max, onChange }: {
  title: string;
  day: string;
  min?: string;
  max?: string;
  onChange: (day: string) => void;
}) => (
  <Row
    title={title}
    trailing={
      <input
        type="date" className="row-input" aria-label={title} value={day} min={min} max={max}
        onChange={(e) => e.target.value && onChange(e.target.value)}
      />
    }
  />
);

export function Field({ label, error, big, ...input }: {
  label: string;
  error?: string | null;
  big?: boolean;
} & InputHTMLAttributes<HTMLInputElement>) {
  const id = useId();
  useEffect(() => {
    // Кнопка бывает ниже экрана: без фокуса ошибку можно не увидеть.
    if (error) document.querySelector<HTMLElement>("[aria-invalid=true]")?.focus();
  }, [error]);
  return (
    <div className={`field ${big ? "big" : ""} ${error ? "bad" : ""}`}>
      <span><label htmlFor={id}>{label}</label></span>
      <input id={id} aria-invalid={Boolean(error)} aria-describedby={error ? `${id}e` : undefined} {...input} />
      {error && <span id={`${id}e`} className="c-penalty">{error}</span>}
    </div>
  );
}
export const NUMERIC = { inputMode: "decimal", autoComplete: "off", enterKeyHint: "done" } as const;

export const Chips = <T extends string | number>({ label, options, selected, onSelect }: {
  label: string;
  options: readonly { id: T; label: string }[];
  selected: T | null | undefined;
  onSelect: (id: T) => void;
}) => (
  <div className="chips" role="group" aria-label={label}>
    {options.map((o) => (
      <button
        key={o.id}
        type="button"
        className="chip"
        aria-pressed={o.id === selected}
        onClick={() => {
          haptic("tap");
          onSelect(o.id);
        }}
      >
        {o.label}
      </button>
    ))}
  </div>
);
export const same = <T extends string | number>(list: readonly T[]) => list.map((id) => ({ id, label: String(id) }));

export const RankBadge = ({ rank }: { rank: Rank }) => (
  <div className="rank-box" role="img" aria-label={`Ранг ${rank.label}`}>
    <div className={rank.short.length > 1 ? "rank wide" : "rank"} aria-hidden>{rank.short}</div>
  </div>
);

export const ScreenBar = ({ title }: { title: string }) => {
  const { back } = useUi();
  return (
    <header className="bar">
      {/* В Telegram есть своя кнопка «Назад» в шапке. */}
      {!webApp() && <IconButton name="left" label="Назад" onClick={back} />}
      <h1 className="heading">{title}</h1>
    </header>
  );
};

/** Открытый <dialog>: фокус внутри, Esc закрывает, фон недоступен. */
export function useModal(onCancel: () => void) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const dialog = ref.current!;
    const before = document.activeElement;
    dialog.showModal();
    return () => {
      dialog.close();
      if (before instanceof HTMLElement) before.focus({ preventScroll: true });
    };
  }, []);
  return {
    ref,
    onCancel: (event: { preventDefault: () => void }) => {
      event.preventDefault();
      onCancel();
    },
  };
}

/** Правка одного значения в нижнем листе. */
export function EditValue({ label, initial, numeric, allowZero, max = 60, onSave }: {
  label: string;
  initial: string;
  numeric?: boolean;
  allowZero?: boolean;
  max?: number;
  onSave: (value: string, number: number) => Promise<{ ok: boolean }>;
}) {
  const { closeSheet } = useUi();
  const [text, setText] = useState(initial);
  const [error, setError] = useState<string | null>(null);
  const save = async () => {
    const number = parseNumber(text);
    if (numeric && (number === null || number < 0 || (number === 0 && !allowZero))) {
      setError(allowZero ? "Введи число, можно ноль" : "Введи число больше нуля");
      return;
    }
    if ((await onSave(text.trim(), number ?? 0)).ok) closeSheet();
  };
  return (
    <form className="stack g16" onSubmit={(e) => { e.preventDefault(); void save(); }}>
      <Field
        label={label} value={text} error={error} autoFocus maxLength={max}
        onChange={(e) => { setText(e.target.value); setError(null); }}
        {...(numeric ? NUMERIC : { autoCapitalize: "none", autoCorrect: "off" })}
      />
      <Button onClick={save}>Сохранить</Button>
    </form>
  );
}
