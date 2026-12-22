import type { Client, InValue, ResultSet, Transaction } from "@libsql/client";
import { bossProgress } from "@/domain/bosses";
import type { SystemEvent } from "@/domain/events";
import { rankFor, type Norm } from "@/domain/game";
import { failureOf, nextWake } from "@/domain/notifications";
import { parseSettings, type Settings } from "@/domain/settings";
import { gameDay, isTimeZone, wallIn, type Day, type Wall } from "@/domain/time";
import { TITLES } from "@/domain/titles";
import { buildWorld, type Snapshot, type World } from "@/domain/world";

/** Одно обращение к данным: транзакция, часы и настройки на её начало. */
export interface Session {
  tx: Transaction;
  now: Date;
  wall: Wall;
  today: Day;
  settings: Settings;
}

export interface StoredEvent {
  id: number;
  event: SystemEvent;
}
export interface State {
  snapshot: Snapshot;
  /** События, окна которых пользователь ещё не видел. */
  events: StoredEvent[];
}
export interface Outcome<T> {
  state: State;
  world: World;
  /** События, появившиеся именно сейчас. */
  fresh: SystemEvent[];
  result: T;
}

export const zoneOf = (settings: Settings) => (isTimeZone(settings.timezone) ? settings.timezone : "UTC");

export async function readSettings(db: Client | Transaction): Promise<Settings> {
  const row = (await db.execute("SELECT value FROM settings WHERE key = 'app'")).rows[0];
  return parseSettings(row ? JSON.parse(String(row.value)) : {});
}

/** Меняет настройки и в базе, и в текущем обращении. */
export async function patchSettings(session: Session, patch: Partial<Settings>): Promise<void> {
  session.settings = { ...session.settings, ...patch };
  await session.tx.execute({
    sql: "INSERT INTO settings (key, value) VALUES ('app', ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
    args: [JSON.stringify(session.settings)],
  });
  session.wall = wallIn(zoneOf(session.settings), session.now);
  session.today = gameDay(session.wall, session.settings.dayEndMinutes);
}

export async function getMeta(db: Client | Transaction, key: string): Promise<string | null> {
  const row = (await db.execute({ sql: "SELECT value FROM meta WHERE key = ?", args: [key] })).rows[0];
  return row ? String(row.value) : null;
}
export const setMeta = (db: Client | Transaction, key: string, value: string | null) =>
  db.execute(
    value === null
      ? { sql: "DELETE FROM meta WHERE key = ?", args: [key] }
      : {
          sql: "INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value",
          args: [key, value],
        },
  );

/** Снимок действующих норм. Только для текущего дня: прошлые неприкосновенны. */
export async function refreshNorms(tx: Transaction, day: Day): Promise<void> {
  await tx.batch([
    { sql: "DELETE FROM day_norms WHERE date = ?", args: [day] },
    {
      sql: `INSERT INTO day_norms (date, item_id, category_id, name, unit, target, xp_weight, any_item, sort)
            SELECT ?, i.id, c.id, i.name, i.unit, i.target, c.xp_weight, c.any_item, i.sort
            FROM quest_items i JOIN categories c ON c.id = i.category_id
            WHERE c.enabled = 1 AND i.enabled = 1 AND i.archived = 0`,
      args: [day],
    },
  ]);
}

/**
 * Заводит все дни от первого до сегодняшнего. Если приложение не открывали
 * неделю, пропущенные дни появятся с нормами, что тогда и действовали.
 */
export async function ensureDays({ tx, today }: Session): Promise<void> {
  const ready = await tx.execute({
    sql: "SELECT 1 FROM days d JOIN day_norms n ON n.date = d.date WHERE d.date = ? LIMIT 1",
    args: [today],
  });
  if (ready.rows.length) return;
  await tx.execute({
    sql: `WITH RECURSIVE span(day) AS (
            SELECT min(?1, coalesce((SELECT min(date) FROM days), ?1))
            UNION ALL SELECT date(day, '+1 day') FROM span WHERE day < ?1
          )
          INSERT OR IGNORE INTO days (date) SELECT day FROM span`,
    args: [today],
  });
  // Строка дня без снимка бывает и у заранее отмеченного отдыха.
  const missing = await tx.execute({
    sql: "SELECT date FROM days WHERE date <= ? AND date NOT IN (SELECT date FROM day_norms) ORDER BY date",
    args: [today],
  });
  for (const row of missing.rows) await refreshNorms(tx, String(row.date));
}

const BOOLEANS = new Set(["enabled", "any_item", "archived", "is_rest"]);
const WALLS = new Set(["bed_at", "wake_at"]);
const camel = (name: string) => name.replace(/_(\w)/g, (_, c: string) => c.toUpperCase());

/** Строки базы → объекты: camelCase, булевы вместо 0/1, без пустых полей. */
function mapRows<T>({ rows, columns }: ResultSet): T[] {
  const names = columns.map((c) => [c, camel(c)] as const);
  return rows.map((row) => {
    const result: Record<string, unknown> = {};
    for (const [column, name] of names) {
      const value = row[column] as InValue;
      if (value === null) continue;
      result[name] = BOOLEANS.has(column) ? value === 1 : WALLS.has(column) ? String(value).slice(0, 16) : value;
    }
    return result as T;
  });
}

async function loadSnapshot({ tx, today, settings }: Session): Promise<Snapshot> {
  const r = await tx.batch([
    "SELECT * FROM categories ORDER BY sort",
    "SELECT * FROM quest_items ORDER BY sort",
    "SELECT * FROM days ORDER BY date",
    "SELECT * FROM day_norms ORDER BY date, sort",
    "SELECT * FROM entries ORDER BY created_at, id",
    "SELECT * FROM incomes ORDER BY date DESC, id DESC",
    "SELECT * FROM sleep_logs",
    "SELECT * FROM subjects ORDER BY id",
    "SELECT * FROM projects ORDER BY id",
    "SELECT * FROM bosses ORDER BY id",
    "SELECT * FROM titles ORDER BY unlocked_on DESC, rowid DESC",
    "SELECT period, went_well, went_wrong, change FROM reflections",
  ]);
  const rows = <T extends keyof Snapshot>(i: number) => mapRows(r[i]!) as Snapshot[T];

  const byDay = new Map<Day, Norm[]>();
  for (const { date, ...norm } of mapRows<Norm & { date: Day }>(r[3]!)) {
    const list = byDay.get(date);
    if (list) list.push(norm);
    else byDay.set(date, [norm]);
  }
  const normSets: Norm[][] = [];
  const normSetByDay: Record<Day, number> = {};
  const known = new Map<string, number>();
  for (const [day, norms] of byDay) {
    const key = JSON.stringify(norms);
    let index = known.get(key);
    if (index === undefined) {
      index = normSets.push(norms) - 1;
      known.set(key, index);
    }
    normSetByDay[day] = index;
  }
  return {
    today,
    settings,
    categories: rows<"categories">(0),
    items: rows<"items">(1),
    days: rows<"days">(2),
    normSets,
    normSetByDay,
    entries: rows<"entries">(4),
    incomes: rows<"incomes">(5),
    sleeps: rows<"sleeps">(6),
    subjects: rows<"subjects">(7),
    projects: rows<"projects">(8),
    bosses: rows<"bosses">(9),
    titles: rows<"titles">(10),
    reflections: rows<"reflections">(11),
  };
}

export const currentWorld = async (session: Session) => buildWorld(await loadSnapshot(session));

/**
 * Фиксирует достижения, которые должны пережить пересчёт: победы, титулы,
 * показанные поздравления. Повторный вызов на тех же данных событий не даёт.
 */
async function settle(session: Session, world: World, includeFailure: boolean): Promise<SystemEvent[]> {
  const { tx, today } = session;
  const events: SystemEvent[] = [];
  const unlock = async (id: string, name: string, description: string) => {
    const added = await tx.execute({
      sql: "INSERT OR IGNORE INTO titles (id, name, description, unlocked_on) VALUES (?, ?, ?, ?)",
      args: [id, name, description, today],
    });
    if (added.rowsAffected) events.push({ type: "title", name, description });
  };

  const failure = includeFailure ? failureOf(world) : null;
  if (failure && session.settings.warnedOn !== today) {
    // Отметка ставится на день показа: одно окно на одно утро.
    await patchSettings(session, { warnedOn: today });
    events.push(failure);
  }
  for (const boss of world.bosses) {
    const progress = bossProgress(boss, world);
    if (progress.status !== "active" || !progress.isReached) continue;
    await tx.execute({ sql: "UPDATE bosses SET defeated_on = ? WHERE id = ?", args: [today, boss.id] });
    events.push({ type: "boss", title: boss.title, rewardXp: boss.rewardXp });
    if (boss.rewardTitle) await unlock(`boss:${boss.id}`, boss.rewardTitle, `Босс «${boss.title}» повержен`);
  }
  const owned = new Set(world.titles.map((t) => t.id));
  for (const title of TITLES) {
    if (!owned.has(title.id) && title.value(world) >= title.goal) {
      await unlock(title.id, title.name, title.description);
    }
  }
  const { level } = world.game;
  const before = session.settings.celebratedLevel;
  if (level > before) {
    await patchSettings(session, { celebratedLevel: level });
    const rank = rankFor(level);
    events.push(rank === rankFor(before) ? { type: "level", level } : { type: "rank", rank: rank.label });
  }
  for (const event of events) {
    await tx.execute({
      sql: "INSERT INTO events (payload, created_at) VALUES (?, ?)",
      args: [JSON.stringify(event), session.now.toISOString()],
    });
  }
  return events;
}

// SQLite пускает одного писателя; очередь избавляет от «database is locked».
let queue: Promise<unknown> = Promise.resolve();
export function exclusive<T>(work: () => Promise<T>): Promise<T> {
  const next = queue.then(work, work);
  queue = next.catch(() => undefined);
  return next;
}

export interface TransactOptions {
  now: Date;
  /** Пояс телефона, если запрос пришёл из приложения. */
  timezone?: string;
  /** Проход по расписанию: запоминает, когда проснуться в следующий раз. */
  scheduled?: boolean;
  /** Показать окно о вчерашнем провале. Ночью по расписанию это ни к чему. */
  includeFailure?: boolean;
}

/**
 * Единственный путь к данным: завести дни → выполнить work → выдать награды →
 * собрать срез. Всё в одной транзакции: ошибка откатывает целиком.
 */
export const transact = <T = void>(
  db: Client,
  options: TransactOptions,
  work?: (session: Session) => Promise<T>,
): Promise<Outcome<T>> =>
  exclusive(async () => {
    const { now } = options;
    const tx = await db.transaction("write");
    try {
      const settings = await readSettings(tx);
      const wall = wallIn(zoneOf(settings), now);
      const session: Session = { tx, now, settings, wall, today: gameDay(wall, settings.dayEndMinutes) };
      const { timezone } = options;
      if (timezone && timezone !== settings.timezone && isTimeZone(timezone)) await patchSettings(session, { timezone });

      await ensureDays(session);
      const result = (await work?.(session)) as T;
      // Работа могла сменить границу дня или заменить базу целиком.
      await ensureDays(session);

      const fresh: SystemEvent[] = [];
      let snapshot = await loadSnapshot(session);
      let world = buildWorld(snapshot);
      // Награда за босса может поднять уровень, а уровень — победить следующего.
      for (let round = 0; round < 5; round++) {
        const events = await settle(session, world, options.includeFailure ?? false);
        if (!events.length) break;
        fresh.push(...events);
        snapshot = await loadSnapshot(session);
        world = buildWorld(snapshot);
      }
      const pending = await tx.execute("SELECT id, payload FROM events ORDER BY id");
      await setMeta(tx, "next_wake", options.scheduled ? nextWake(world, session.wall) : null);
      await tx.commit();
      const events = pending.rows.map((r) => ({ id: Number(r.id), event: JSON.parse(String(r.payload)) as SystemEvent }));
      return { state: { snapshot, events }, world, fresh, result };
    } finally {
      tx.close();
    }
  });
