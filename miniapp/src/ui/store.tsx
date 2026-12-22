"use client";

import {
  createContext, use, useCallback, useEffect, useMemo, useState, type ComponentType, type ReactNode,
} from "react";
import type { CategoryId } from "@/domain/catalog";
import { endOfDay, minutesBetween, wallIn, type Day, type Wall } from "@/domain/time";
import { buildWorld, type World } from "@/domain/world";
import type { Action } from "@/server/actions";
import type { State, StoredEvent } from "@/server/store";
import { ApiError, dataAge, deviceZone, inOrder, request, temporaryId } from "./api";
import { applyOptimistic } from "./optimistic";

export type Screen =
  | { name: "day"; day: Day }
  | { name: "week"; key: string }
  | { name: "month"; key: string }
  | { name: "reflection"; period: string }
  | { name: "income" }
  | { name: "settings" }
  | { name: "category"; id: CategoryId }
  | { name: "backup" };

export type Tone = "neutral" | "victory" | "penalty";
export interface WindowSpec {
  title: string;
  body: string;
  confirm?: string;
  cancel?: string;
  tone?: Tone;
}
interface Toast {
  text: string;
  action?: { label: string; run: () => void };
}
export type ActResult = { ok: true; result: unknown; state: State } | { ok: false };

interface Ui {
  world: World;
  events: StoredEvent[];
  /** Отправляет действие. Ошибку показывает сам. */
  act: (action: Action) => Promise<ActResult>;
  syncCodeforces: (quiet?: boolean) => Promise<void>;
  stack: Screen[];
  push: (screen: Screen) => void;
  back: () => void;
  sheet: { title: string; content: ReactNode } | null;
  openSheet: (title: string, content: ReactNode) => void;
  closeSheet: () => void;
  ask: (spec: WindowSpec) => Promise<boolean>;
  question: (WindowSpec & { resolve: (ok: boolean) => void }) | null;
  notify: (text: string, action?: Toast["action"]) => void;
  toast: Toast | null;
}

const Context = createContext<Ui | null>(null);
export function useUi(): Ui {
  const ui = use(Context);
  if (!ui) throw new Error("useUi вне Provider");
  return ui;
}
export const useWorld = () => useUi().world;

interface Pending {
  id: number;
  action: Action;
}

export function Provider({ children, fallback: Fallback }: {
  children: ReactNode;
  /** Пока данных нет: загрузка или ошибка с повтором. */
  fallback: ComponentType<{ error: string | null; retry: () => void }>;
}) {
  const [server, setServer] = useState<State | null>(null);
  const [pending, setPending] = useState<Pending[]>([]);
  const [fatal, setFatal] = useState<string | null>(null);
  const [stack, setStack] = useState<Screen[]>([]);
  const [sheet, setSheet] = useState<Ui["sheet"]>(null);
  const [question, setQuestion] = useState<Ui["question"]>(null);
  const [toast, setToast] = useState<Toast | null>(null);

  const notify = useCallback<Ui["notify"]>((text, action) => setToast({ text, action }), []);
  useEffect(() => {
    if (!toast) return;
    const timer = setTimeout(() => setToast(null), 5000);
    return () => clearTimeout(timer);
  }, [toast]);

  const act = useCallback<Ui["act"]>((action) => {
    const id = temporaryId();
    setPending((list) => [...list, { id, action }]);
    return inOrder(async (): Promise<ActResult> => {
      try {
        const { state, result } = await request(action);
        setServer(state);
        setFatal(null);
        return { ok: true, result, state };
      } catch (error) {
        const message = error instanceof ApiError ? error.message : "Что-то сломалось. Попробуй ещё раз.";
        if (action.type === "load") setFatal(message);
        else setToast({ text: message });
        return { ok: false };
      } finally {
        setPending((list) => list.filter((p) => p.id !== id));
      }
    });
  }, []);

  const syncCodeforces = useCallback<Ui["syncCodeforces"]>(
    async (quiet = false) => {
      // Мимо очереди: Codeforces отвечает секундами, а записи ждать не должны.
      try {
        const { result } = await request({ type: "syncCodeforces" });
        const { added, rating } = result as { added: number; rating: number | null };
        await act({ type: "load" });
        if (!quiet) notify(`Новых задач: ${added}. Рейтинг: ${rating ?? "пока нет"}.`);
      } catch (error) {
        if (!quiet && error instanceof ApiError) notify(error.message);
      }
    },
    [act, notify],
  );

  const view = useMemo(
    () => server && pending.reduce((state, p) => applyOptimistic(state, p.action, p.id), server),
    [server, pending],
  );
  const snapshot = view?.snapshot;
  const world = useMemo(() => (snapshot ? buildWorld(snapshot) : null), [snapshot]);

  useEffect(() => {
    // Таймер отменяется при повторном монтировании: загрузка идёт один раз.
    const start = setTimeout(async () => {
      const loaded = await act({ type: "load" });
      if (!loaded.ok) return;
      const { cfHandle, cfSyncedAt } = loaded.state.snapshot.settings;
      const stale = !cfSyncedAt || Date.now() - Date.parse(cfSyncedAt) > 600_000;
      if (cfHandle && stale) void syncCodeforces(true);
    });
    const onReturn = () => {
      if (document.visibilityState === "visible" && dataAge() > 60_000) void act({ type: "load" });
    };
    document.addEventListener("visibilitychange", onReturn);
    return () => {
      clearTimeout(start);
      document.removeEventListener("visibilitychange", onReturn);
    };
  }, [act, syncCodeforces]);

  // Новый день наступает сам, пока приложение открыто.
  const today = world?.today;
  const dayEnd = world?.settings.dayEndMinutes;
  useEffect(() => {
    if (today === undefined || dayEnd === undefined) return;
    const left = minutesBetween(wallIn(deviceZone(), new Date()), endOfDay(today, dayEnd));
    const timer = setTimeout(() => void act({ type: "load" }), Math.max(1, left) * 60_000 + 1000);
    return () => clearTimeout(timer);
  }, [today, dayEnd, act]);

  const ui = useMemo<Ui | null>(
    () =>
      world && view
        ? {
            world,
            events: view.events,
            act,
            syncCodeforces,
            stack,
            push: (screen) => setStack((s) => [...s, screen]),
            back: () => setStack((s) => s.slice(0, -1)),
            sheet,
            openSheet: (title, content) => setSheet({ title, content }),
            closeSheet: () => setSheet(null),
            ask: (spec) =>
              new Promise((resolve) =>
                setQuestion({
                  ...spec,
                  resolve: (ok) => {
                    setQuestion(null);
                    resolve(ok);
                  },
                }),
              ),
            question,
            notify,
            toast,
          }
        : null,
    [world, view, act, syncCodeforces, stack, sheet, question, notify, toast],
  );

  const retry = useCallback(() => {
    setFatal(null);
    void act({ type: "load" });
  }, [act]);

  if (!ui) return <Fallback error={fatal} retry={retry} />;
  return <Context value={ui}>{children}</Context>;
}

/** Показания часов телефона, обновляются дважды в минуту. */
export function useWall(): Wall {
  const [wall, setWall] = useState(() => wallIn(deviceZone(), new Date()));
  useEffect(() => {
    const timer = setInterval(() => setWall(wallIn(deviceZone(), new Date())), 30_000);
    return () => clearInterval(timer);
  }, []);
  return wall;
}
