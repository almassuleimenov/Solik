import type { Client } from "@libsql/client";
import { dueNotifications, quickLogs, statusText } from "@/domain/notifications";
import { wallIn, wallMinutes } from "@/domain/time";
import { formatMinutes } from "@/domain/format";
import { addEntry, perform, type Action } from "./actions";
import { ownerId } from "./auth";
import { backupName, exportJson, saveBackup } from "./backup";
import { syncCodeforces } from "./codeforces";
import { UserError } from "./errors";
import {
  currentWorld, exclusive, getMeta, patchSettings, readSettings, setMeta, transact, zoneOf, type Outcome, type State,
} from "./store";
import {
  announce, callTelegram, notificationButtons, openButton, questButtons, sendDocument, sendMessage, updateStatus,
} from "./telegram";

export interface ActionResponse {
  state: State;
  result: unknown;
  /** Работа с Telegram, которую можно сделать уже после ответа телефону. */
  afterwards: () => Promise<void>;
}

/** Действие из приложения. */
export async function runAction(db: Client, action: Action, now: Date, timezone?: string): Promise<ActionResponse> {
  let external: unknown;
  if (action.type === "syncCodeforces") {
    external = await syncCodeforces(db, now, { force: true });
    if (!external) throw new UserError("Сначала укажи хэндл.");
  }
  if (action.type === "sendBackup") await deliverBackup(db, now, action.id);
  const outcome = await transact(db, { now, timezone, includeFailure: true }, (s) => perform(s, action));
  return {
    state: outcome.state,
    result: outcome.result ?? external,
    // Приложение открыто и окно уже на экране, поэтому сообщение без звука.
    afterwards: () => followUp(db, outcome, true),
  };
}

export async function followUp(db: Client, { fresh, world }: Outcome<unknown>, silent: boolean) {
  await announce(fresh, world, silent);
  if (world.settings.welcomed) await updateStatus(db, world);
}

async function deliverBackup(db: Client, now: Date, id?: number) {
  let data: string;
  let date = now;
  if (id === undefined) data = await exportJson(db, now);
  else {
    const row = (await db.execute({ sql: "SELECT data, created_at FROM backups WHERE id = ?", args: [id] })).rows[0];
    if (!row) throw new UserError("Этой копии уже нет.");
    data = String(row.data);
    date = new Date(String(row.created_at));
  }
  const sent = await sendDocument(backupName(date), data, "Резервная копия. Внутри доходы и заметки: не пересылай её.");
  if (!sent.ok) throw new UserError("Бот не смог отправить файл. Открой чат с ботом и нажми «Старт».");
}

/** Один проход расписания. Вызывается раз в минуту, обычно выходит сразу. */
export async function tick(db: Client, now: Date): Promise<{ sent: string[] }> {
  const settings = await readSettings(db);
  // До первого открытия пояс неизвестен и писать некому.
  if (!settings.welcomed) return { sent: [] };

  // Сначала Codeforces: решённая задача может отменить напоминание.
  const synced = await syncCodeforces(db, now).catch((error: unknown) => {
    if (!(error instanceof UserError)) throw error;
    return null;
  });
  const wall = wallIn(zoneOf(settings), now);
  const lastBackup = settings.lastWeeklyBackup ? Date.parse(settings.lastWeeklyBackup) : 0;
  const backupDue = now.getTime() - lastBackup >= 7 * 86_400_000;
  const wake = await getMeta(db, "next_wake");
  if (wake && wall < wake && !synced?.changed && !backupDue) return { sent: [] };

  const outcome = await transact(db, { now, scheduled: true });
  await followUp(db, outcome, false);

  const sent: string[] = [];
  let retry = false;
  for (const item of dueNotifications(outcome.world, wall)) {
    // Сначала занимаем ключ: два одновременных прохода не пришлют дубль.
    const claim = await db.execute({
      sql: "INSERT OR IGNORE INTO sent_notifications (key, sent_at) VALUES (?, ?)",
      args: [item.key, now.toISOString()],
    });
    if (!claim.rowsAffected) continue;
    const message = await sendMessage(`${item.title}\n${item.body}`, notificationButtons(outcome.world, item));
    if (message.ok) sent.push(item.key);
    else if (message.code === 0 || message.code === 429 || message.code >= 500) {
      // Временный сбой: освобождаем ключ и повторяем через минуту.
      await db.execute({ sql: "DELETE FROM sent_notifications WHERE key = ?", args: [item.key] });
      retry = true;
    }
  }

  if (backupDue) {
    const data = await exclusive(() => saveBackup(db, "weekly", now));
    await sendDocument(backupName(now), data, "Еженедельная копия. Внутри доходы и заметки: не пересылай её.");
    await transact(db, { now, scheduled: true }, (s) =>
      patchSettings(s, { lastWeeklyBackup: now.toISOString() }),
    );
  }
  if (retry) await setMeta(db, "next_wake", null);
  return { sent };
}

interface Update {
  message?: { text?: string; chat: { id: number }; from?: { id: number } };
  callback_query?: {
    id: string;
    data?: string;
    from: { id: number };
    message?: { message_id: number };
  };
}

/** Сообщения и кнопки в чате с ботом. */
export async function handleUpdate(db: Client, update: Update, now: Date): Promise<void> {
  const { message, callback_query: query } = update;
  if (message?.text) {
    const command = message.text.split(/[\s@]/)[0];
    const from = message.from?.id;
    if (from === undefined) return;
    if (from !== ownerId()) {
      // id нужен при первой настройке; больше чужим бот ничего не говорит.
      if (command === "/start" || command === "/id") {
        await callTelegram("sendMessage", {
          chat_id: message.chat.id,
          text: `Это личное приложение. Твой Telegram ID: ${from}`,
        });
      }
      return;
    }
    if (command === "/start") {
      await sendMessage(
        "[Система] Игрок опознан.\nЗдесь будут приходить квесты, напоминания и награды. Нормы можно закрывать кнопками прямо в чате.",
        [openButton()],
      );
    } else if (command === "/today") {
      const { world } = await transact(db, { now });
      await sendMessage(statusText(world), questButtons(world));
    } else if (command === "/backup") {
      await deliverBackup(db, now);
    } else if (command === "/id") {
      await sendMessage(`Твой Telegram ID: ${from}`);
    }
    return;
  }

  if (!query || query.from.id !== ownerId()) return;
  const answer = (text: string) => callTelegram("answerCallbackQuery", { callback_query_id: query.id, text });
  try {
    const [kind, day, itemId] = (query.data ?? "").split(":");
    let reply = "";
    const outcome = await transact(db, { now }, async (session) => {
      if (kind === "bed" || kind === "wake") {
        const time = formatMinutes(wallMinutes(session.wall));
        await perform(session, { type: kind === "bed" ? "goToBed" : "wakeUp" });
        reply = kind === "bed" ? `Отбой в ${time}. Утром отметь подъём.` : `Подъём в ${time}. Сон записан.`;
        return;
      }
      if (kind !== "log" || !itemId) throw new UserError("Кнопка устарела.");
      if (day !== session.today) throw new UserError("Этот день уже закончился.");
      const log = quickLogs(await currentWorld(session)).find((q) => q.itemId === itemId);
      if (!log) throw new UserError("Уже засчитано.");
      await addEntry(session, { day: session.today, itemId, amount: log.amount });
      reply = `Записано. ${log.label}`;
    });
    await answer(reply);
    if (query.message) {
      await callTelegram("editMessageReplyMarkup", {
        chat_id: ownerId(),
        message_id: query.message.message_id,
        reply_markup: { inline_keyboard: kind === "log" ? questButtons(outcome.world) : [openButton()] },
      });
    }
    await followUp(db, outcome, false);
  } catch (error) {
    if (!(error instanceof UserError)) throw error;
    await answer(error.message);
  }
}
