import { dirname } from "node:path";
import { mkdirSync } from "node:fs";
import { createClient, type Client } from "@libsql/client";
import { saveBackup } from "./backup";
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

async function open(): Promise<Client> {
  const url = process.env.DATABASE_URL || "file:data/sistema.db";
  if (url.startsWith("file:")) {
    if (process.env.VERCEL) throw new Error("На Vercel нужен DATABASE_URL от Turso: локальный файл там не сохранится.");
    mkdirSync(dirname(url.slice("file:".length)), { recursive: true });
  }
  const db = createClient({ url, authToken: process.env.DATABASE_AUTH_TOKEN });
  await migrate(db, () => saveBackup(db, "before-migration", new Date()));
  return db;
}
