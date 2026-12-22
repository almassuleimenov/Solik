import type { Client } from "@libsql/client";
import { CATEGORIES, DEFAULT_ITEMS } from "@/domain/catalog";

/**
 * Таблицы и имена столбцов совпадают с версией для iPhone, поэтому её копии
 * импортируются без преобразования. Запись: "имя тип", «?» — может быть
 * пустым, «=…» — значение по умолчанию. Типы day, wall и cat хранятся текстом,
 * но при импорте проверяются строже.
 */
export const TABLES = {
  settings: { columns: ["key text", "value text"], primary: "key" },
  categories: {
    columns: ["id cat", "enabled bool =1", "xp_weight real =1", "any_item bool =0", "sort int"],
    primary: "id",
  },
  quest_items: {
    columns: [
      "id text", "category_id cat", "name text", "unit text", "target real",
      "enabled bool =1", "archived bool =0", "sort int",
    ],
    primary: "id",
  },
  days: { columns: ["date day", "is_rest bool =0", "note text =''"], primary: "date" },
  day_norms: {
    columns: [
      "date day", "item_id text", "category_id cat", "name text", "unit text",
      "target real", "xp_weight real", "any_item bool", "sort int",
    ],
    primary: "date, item_id",
  },
  subjects: { columns: ["id int", "name text", "archived bool =0"], primary: "id" },
  projects: { columns: ["id int", "name text", "archived bool =0"], primary: "id" },
  entries: {
    columns: [
      "id int", "date day", "item_id text", "category_id cat", "amount real", "source text ='manual'",
      "external_id text?", "created_at text", "platform text?", "title text?", "url text?", "rating int?",
      "topic text?", "activity text?", "subject_id int?", "project_id int?",
    ],
    primary: "id",
  },
  incomes: {
    columns: [
      "id int", "date day", "amount_minor int", "currency text", "rate_to_kzt real",
      "client text =''", "note text =''",
    ],
    primary: "id",
  },
  sleep_logs: { columns: ["date day", "bed_at wall", "wake_at wall", "source text ='manual'"], primary: "date" },
  bosses: {
    columns: [
      "id int", "title text", "metric text", "unit text =''", "start_value real =0", "target_value real",
      "manual_value real =0", "period text", "start_date day", "deadline day", "reward_xp int",
      "reward_title text =''", "defeated_on day?",
    ],
    primary: "id",
  },
  titles: { columns: ["id text", "name text", "description text", "unlocked_on day"], primary: "id" },
  reflections: {
    columns: ["period text", "went_well text =''", "went_wrong text =''", "change text =''", "updated_at text"],
    primary: "period",
  },
} as const;
export type TableName = keyof typeof TABLES;
export const TABLE_NAMES = Object.keys(TABLES) as TableName[];

export type ColumnType = "text" | "int" | "real" | "bool" | "day" | "wall" | "cat";
export interface Column {
  name: string;
  type: ColumnType;
  nullable: boolean;
  fallback: string | null;
}
export const columnsOf = (table: TableName): Column[] =>
  TABLES[table].columns.map((spec) => {
    const [, name, type, nullable, fallback] = /^(\w+) (\w+)(\?)?(?: =(.+))?$/.exec(spec)!;
    return { name: name!, type: type as ColumnType, nullable: Boolean(nullable), fallback: fallback ?? null };
  });

const SQL_TYPE = { text: "TEXT", day: "TEXT", wall: "TEXT", cat: "TEXT", int: "INTEGER", bool: "INTEGER", real: "REAL" };

function createTable(table: TableName): string {
  const { primary } = TABLES[table];
  const columns = columnsOf(table).map((c) => {
    // INTEGER PRIMARY KEY в самом столбце даёт автоматические номера.
    if (c.type === "int" && primary === c.name) return `${c.name} INTEGER PRIMARY KEY AUTOINCREMENT`;
    return [c.name, SQL_TYPE[c.type], c.nullable ? "" : "NOT NULL", c.fallback ? `DEFAULT ${c.fallback}` : ""]
      .filter(Boolean)
      .join(" ");
  });
  if (!columns[0]!.includes("PRIMARY KEY")) columns.push(`PRIMARY KEY (${primary})`);
  return `CREATE TABLE ${table} (${columns.join(", ")})`;
}

/** Служебные таблицы сервера. В резервные копии не попадают. */
const SERVICE_TABLES = [
  "CREATE TABLE sent_notifications (key TEXT PRIMARY KEY, sent_at TEXT NOT NULL)",
  "CREATE TABLE events (id INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL, created_at TEXT NOT NULL)",
  "CREATE TABLE backups (id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, created_at TEXT NOT NULL, data TEXT NOT NULL)",
];
const INDEXES = [
  "CREATE INDEX entries_date ON entries (date)",
  "CREATE UNIQUE INDEX entries_external ON entries (external_id)",
  "CREATE INDEX incomes_date ON incomes (date)",
];

export const seedCatalog = () => [
  ...CATEGORIES.map((c, i) => ({
    sql: "INSERT INTO categories (id, sort, any_item) VALUES (?, ?, ?)",
    // Учёба закрывается минутами или заданием, остальное — целиком.
    args: [c.id, i, c.id === "int" ? 1 : 0],
  })),
  ...DEFAULT_ITEMS.map(([id, category, name, unit, target, enabled], i) => ({
    sql: "INSERT INTO quest_items (id, category_id, name, unit, target, enabled, sort) VALUES (?, ?, ?, ?, ?, ?, ?)",
    args: [id, category, name, unit, target, enabled ? 1 : 0, i],
  })),
];

/**
 * Шаги обновления: ключ — версия, на которую переходим. Столбцы и таблицы не
 * удалять и не переименовывать; новый столбец — с «?» или «=…» в TABLES и тем
 * же ALTER TABLE здесь.
 */
export const MIGRATIONS: Record<number, string[]> = {};
export const SCHEMA_VERSION = 1;

/**
 * Приводит базу к текущей версии. beforeUpgrade обязан сохранить копию: если
 * он упал, обновление не начинается.
 */
export async function migrate(
  db: Client,
  beforeUpgrade: (from: number) => Promise<unknown>,
  steps = MIGRATIONS,
  target = SCHEMA_VERSION,
): Promise<void> {
  await db.execute("CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)");
  const row = (await db.execute("SELECT value FROM meta WHERE key = 'schema_version'")).rows[0];
  const current = row ? Number(row.value) : 0;
  if (current === target) return;
  if (current > target) throw new Error("База новее приложения: разверни свежую версию кода.");

  if (current === 0) {
    const claim = { sql: "INSERT INTO meta (key, value) VALUES ('schema_version', ?)", args: [String(target)] };
    try {
      // Строка версии идёт первой: второй параллельный запуск упадёт на ней.
      await db.batch([claim, ...TABLE_NAMES.map(createTable), ...SERVICE_TABLES, ...INDEXES, ...seedCatalog()], "write");
    } catch (error) {
      const winner = await db.execute("SELECT value FROM meta WHERE key = 'schema_version'");
      if (!winner.rows.length) throw error;
    }
    return;
  }
  await beforeUpgrade(current);
  for (let version = current + 1; version <= target; version++) {
    const step = steps[version];
    if (!step) throw new Error(`Нет шага миграции на версию ${version}.`);
    await db.batch(
      [...step, { sql: "UPDATE meta SET value = ? WHERE key = 'schema_version'", args: [String(version)] }],
      "write",
    );
  }
}
