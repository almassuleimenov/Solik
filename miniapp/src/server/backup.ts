import type { Client, InStatement, InValue, Transaction } from "@libsql/client";
import { CATEGORY_IDS } from "@/domain/catalog";
import { isDay, isWall } from "@/domain/time";
import { UserError } from "./errors";
import { columnsOf, SCHEMA_VERSION, TABLE_NAMES, type Column, type TableName } from "./schema";

export const BACKUP_KINDS = {
  weekly: { label: "Еженедельная", keep: 4 },
  "before-import": { label: "Перед импортом", keep: 3 },
  "before-reset": { label: "Перед сбросом", keep: 3 },
  "before-migration": { label: "Перед обновлением базы", keep: 3 },
} as const;
export type BackupKind = keyof typeof BACKUP_KINDS;

type Row = Record<string, InValue>;
type Runner = Client | Transaction;

const FORMAT = "sistema-backup";

/** Копия в том же формате, что у версии для iPhone. */
export async function exportJson(db: Runner, now: Date): Promise<string> {
  const results = await db.batch(TABLE_NAMES.map((t) => `SELECT * FROM ${t}`));
  const tables = Object.fromEntries(
    TABLE_NAMES.map((t, i) => {
      const { rows, columns } = results[i]!;
      return [t, rows.map((row) => Object.fromEntries(columns.map((c) => [c, row[c]])))];
    }),
  );
  const version = await db.execute("SELECT value FROM meta WHERE key = 'schema_version'");
  return JSON.stringify({
    format: FORMAT,
    formatVersion: 1,
    schemaVersion: Number(version.rows[0]?.value ?? SCHEMA_VERSION),
    exportedAt: now.toISOString(),
    tables,
  });
}

export async function saveBackup(db: Runner, kind: BackupKind, now: Date): Promise<string> {
  const data = await exportJson(db, now);
  await db.batch([
    { sql: "INSERT INTO backups (kind, created_at, data) VALUES (?, ?, ?)", args: [kind, now.toISOString(), data] },
    {
      sql: "DELETE FROM backups WHERE kind = ? AND id NOT IN (SELECT id FROM backups WHERE kind = ? ORDER BY id DESC LIMIT ?)",
      args: [kind, kind, BACKUP_KINDS[kind].keep],
    },
  ]);
  return data;
}

export const backupName = (now: Date) => `sistema-backup-${now.toISOString().slice(0, 16).replace(/[T:]/g, "-")}.json`;

function isValid(value: unknown, { type, nullable }: Column): value is InValue {
  if (value === null) return nullable;
  switch (type) {
    case "int":
    case "bool":
      return Number.isInteger(value);
    case "real":
      return typeof value === "number";
    case "day":
      return typeof value === "string" && isDay(value);
    case "wall":
      return typeof value === "string" && isWall(value.slice(0, 16));
    case "cat":
      return (CATEGORY_IDS as string[]).includes(value as string);
    case "text":
      return typeof value === "string";
  }
}

function validateRow(table: TableName, columns: Column[], row: unknown): Row {
  if (typeof row !== "object" || row === null) throw new UserError(`Копия повреждена: таблица «${table}».`);
  const source = row as Record<string, unknown>;
  const result: Row = {};
  for (const column of columns) {
    const value = source[column.name];
    if (value === undefined && (column.nullable || column.fallback !== null)) continue;
    if (!isValid(value, column)) throw new UserError(`Копия повреждена: «${table}.${column.name}».`);
    result[column.name] = value;
  }
  return result;
}

/** Проверяет файл целиком до того, как тронуть базу. */
export function parseBackup(source: string): Map<TableName, Row[]> {
  let json: { format?: unknown; formatVersion?: unknown; schemaVersion?: unknown; tables?: unknown };
  try {
    json = JSON.parse(source) ?? {};
  } catch {
    throw new UserError("Это не JSON: файл повреждён или не тот.");
  }
  if (json.format !== FORMAT) throw new UserError("Это не резервная копия «Системы».");
  const { formatVersion, schemaVersion, tables } = json;
  if (typeof formatVersion !== "number" || typeof schemaVersion !== "number" || !tables || typeof tables !== "object") {
    throw new UserError("Копия повреждена: нет обязательных полей.");
  }
  if (formatVersion > 1 || schemaVersion > SCHEMA_VERSION) {
    throw new UserError("Копия сделана более новой версией приложения. Сначала обнови его.");
  }
  const result = new Map<TableName, Row[]>();
  for (const table of TABLE_NAMES) {
    const rows = (tables as Record<string, unknown>)[table];
    if (rows === undefined && schemaVersion < SCHEMA_VERSION) continue;
    if (!Array.isArray(rows)) throw new UserError(`Копия повреждена: нет таблицы «${table}».`);
    const columns = columnsOf(table);
    result.set(table, rows.map((row) => validateRow(table, columns, row)));
  }
  // Экраны рассчитывают на все шесть категорий.
  const categories = new Set(result.get("categories")?.map((c) => c.id));
  if (CATEGORY_IDS.some((id) => !categories.has(id))) throw new UserError("Копия неполная: в ней не все категории.");
  for (const [table, key] of [["subjects", "subject_id"], ["projects", "project_id"]] as const) {
    const known = new Set(result.get(table)?.map((r) => r.id));
    if (result.get("entries")?.some((e) => e[key] != null && !known.has(e[key]))) {
      throw new UserError("Копия повреждена: связи между таблицами.");
    }
  }
  return result;
}

/** Заменяет все данные. Вызывать внутри транзакции и после saveBackup. */
export async function restoreRows(tx: Transaction, tables: Map<TableName, Row[]>): Promise<void> {
  const statements: InStatement[] = TABLE_NAMES.map((t) => `DELETE FROM ${t}`);
  for (const [table, rows] of tables) {
    for (const row of rows) {
      const names = Object.keys(row);
      statements.push({
        sql: `INSERT INTO ${table} (${names.join(", ")}) VALUES (${names.map(() => "?").join(", ")})`,
        args: Object.values(row),
      });
    }
  }
  for (let i = 0; i < statements.length; i += 500) await tx.batch(statements.slice(i, i + 500));
}
