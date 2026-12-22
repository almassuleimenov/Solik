import { dirname } from "node:path";
import { mkdirSync } from "node:fs";
import { createClient, type Client } from "@libsql/client";
import { saveBackup } from "./backup";
import { ConfigError } from "./errors";
import { migrate } from "./schema";

let ready: Promise<Client> | undefined;

/** Одно подключение на процесс; первая выдача создаёт или обновляет схему. */
export function database(): Promise<Client> {
  ready ??= open().catch((error: unknown) => {
    ready = undefined;
    throw error;
  });
  return ready;
}

/** Вставленное в Vercel значение: без пробелов и кавычек по краям. */
const setting = (name: string) => (process.env[name] ?? "").trim().replace(/^["']|["']$/g, "");

async function open(): Promise<Client> {
  const url = setting("DATABASE_URL") || "file:data/sistema.db";
  if (url.startsWith("file:")) {
    if (process.env.VERCEL) {
      throw new ConfigError("На сервере не задан DATABASE_URL. Добавь в Vercel адрес базы Turso (libsql://…) и сделай Redeploy.");
    }
    mkdirSync(dirname(url.slice("file:".length)), { recursive: true });
  }
  try {
    const db = createClient({ url, authToken: setting("DATABASE_AUTH_TOKEN") || undefined });
    await migrate(db, () => saveBackup(db, "before-migration", new Date()));
    return db;
  } catch (error) {
    const hint = databaseProblem(error);
    throw hint ? new ConfigError(hint, { cause: error }) : error;
  }
}

/** Понятная причина, если дело в настройках. Сам текст ошибки не показываем: в нём бывает токен. */
export function databaseProblem(error: unknown): string | null {
  if (!(error instanceof Error)) return null;
  const cause = error.cause as { status?: number; code?: string } | undefined;
  if (/URL_/.test((error as { code?: string }).code ?? "")) {
    return "DATABASE_URL записан неверно. Нужен адрес вида libsql://имя-базы.turso.io. Исправь его в Vercel и сделай Redeploy.";
  }
  if (cause?.status === 401 || cause?.status === 403 || /invalid header value/.test(error.message)) {
    return "Turso не принял DATABASE_AUTH_TOKEN. Создай для этой базы новый токен, вставь его в Vercel и сделай Redeploy.";
  }
  if (cause?.status === 404 || cause?.code === "ENOTFOUND") {
    return "База по адресу DATABASE_URL не найдена. Скопируй адрес из Turso заново и сделай Redeploy.";
  }
  if (/BLOCKED|READONLY|read-?only/i.test(error.message)) {
    return "Токен DATABASE_AUTH_TOKEN только для чтения. Создай токен с правом записи и сделай Redeploy.";
  }
  return null;
}
