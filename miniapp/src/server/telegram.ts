import type { Client } from "@libsql/client";
import { describeEvent, type SystemEvent } from "@/domain/events";
import { quickLogs, statusText, type Planned } from "@/domain/notifications";
import type { World } from "@/domain/world";
import { ownerId } from "./auth";
import { getMeta, setMeta } from "./store";

export type TelegramResult<T> = { ok: true; result: T } | { ok: false; code: number; description: string };
export interface Button {
  text: string;
  callback_data?: string;
  web_app?: { url: string };
}

/** Вызов Bot API. Не бросает: сбой Telegram не должен ломать запись квеста. */
export async function callTelegram<T = unknown>(method: string, body: object | FormData): Promise<TelegramResult<T>> {
  const token = process.env.TELEGRAM_BOT_TOKEN;
  if (!token) return { ok: false, code: 0, description: "TELEGRAM_BOT_TOKEN не задан" };
  try {
    const form = body instanceof FormData;
    const response = await fetch(`https://api.telegram.org/bot${token}/${method}`, {
      method: "POST",
      headers: form ? undefined : { "content-type": "application/json" },
      body: form ? body : JSON.stringify(body),
      signal: AbortSignal.timeout(10_000),
    });
    const json = (await response.json()) as { ok: boolean; result: T; error_code?: number; description?: string };
    if (json.ok) return { ok: true, result: json.result };
    return { ok: false, code: json.error_code ?? response.status, description: json.description ?? "" };
  } catch (error) {
    // Адрес запроса содержит токен, поэтому в журнал идёт только тип ошибки.
    return { ok: false, code: 0, description: error instanceof Error ? error.name : "сбой сети" };
  }
}

export function openButton(text = "Открыть Систему", go?: string): Button[] {
  const url = process.env.APP_URL;
  return url ? [{ text, web_app: { url: go ? `${url}?go=${go}` : url } }] : [];
}

export const sendMessage = (text: string, buttons: Button[][] = [], silent = false) =>
  callTelegram<{ message_id: number }>("sendMessage", {
    chat_id: ownerId(),
    text,
    disable_notification: silent,
    reply_markup: { inline_keyboard: buttons.filter((row) => row.length) },
  });

export function sendDocument(name: string, data: string, caption: string) {
  const form = new FormData();
  form.set("chat_id", String(ownerId()));
  form.set("caption", caption);
  form.set("document", new Blob([data], { type: "application/json" }), name);
  return callTelegram("sendDocument", form);
}

/** Кнопки под напоминанием: закрыть норму, не открывая приложение. */
export function questButtons(world: World): Button[][] {
  const logs = quickLogs(world).map((q) => [{ text: q.label, callback_data: `log:${world.today}:${q.itemId}` }]);
  return [...logs, openButton()];
}

export function notificationButtons(world: World, item: Planned): Button[][] {
  switch (item.kind) {
    case "bedtime":
      return [[{ text: "Ложусь спать", callback_data: "bed" }]];
    case "weekly":
      return [openButton("Подвести итоги", "week")];
    case "morning":
      return [
        world.settings.pendingBedAt ? [{ text: "Проснулся: записать сон", callback_data: "wake" }] : [],
        openButton(),
      ];
    default:
      return questButtons(world);
  }
}

/** Мгновенные сообщения. О провале говорят утреннее сообщение и окно в приложении. */
export async function announce(events: SystemEvent[], world: World, silent: boolean): Promise<void> {
  if (!world.settings.notificationsEnabled) return;
  for (const event of events) {
    if (event.type === "failed") continue;
    const { title, body } = describeEvent(event);
    await sendMessage(`[Система] ${title}\n${body}`, [], silent);
  }
}

/** Держит в чате одно закреплённое сообщение со статусом: замена виджету. */
export async function updateStatus(db: Client, world: World): Promise<void> {
  const raw = await getMeta(db, "status_message");
  const known = raw ? (JSON.parse(raw) as { id: number; text: string }) : null;
  if (!world.settings.statusMessage) {
    if (known) {
      await callTelegram("deleteMessage", { chat_id: ownerId(), message_id: known.id });
      await setMeta(db, "status_message", null);
    }
    return;
  }
  const text = statusText(world);
  if (known?.text === text) return;
  const markup = { inline_keyboard: [openButton()].filter((row) => row.length) };
  if (known) {
    const edited = await callTelegram("editMessageText", {
      chat_id: ownerId(), message_id: known.id, text, reply_markup: markup,
    });
    if (edited.ok) return void (await setMeta(db, "status_message", JSON.stringify({ id: known.id, text })));
    // 400 — сообщение удалили; остальное временно, попробуем в следующий раз.
    if (edited.code !== 400) return;
  }
  const sent = await sendMessage(text, markup.inline_keyboard, true);
  if (!sent.ok) return;
  await setMeta(db, "status_message", JSON.stringify({ id: sent.result.message_id, text }));
  await callTelegram("pinChatMessage", {
    chat_id: ownerId(), message_id: sent.result.message_id, disable_notification: true,
  });
}
