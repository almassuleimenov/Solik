import type { Client } from "@libsql/client";
import { ITEM } from "@/domain/catalog";
import { parseSolve, type Solve } from "@/domain/codeforces";
import { gameDay, wallIn } from "@/domain/time";
import { UserError } from "./errors";
import { exclusive, getMeta, patchSettings, readSettings, setMeta, zoneOf } from "./store";

const PAGE = 200;
const MAX_PAGES = 25;
const INTERVAL_MS = 10 * 60_000;

async function call(method: string, query: Record<string, string>): Promise<unknown[]> {
  let response: Response;
  try {
    response = await fetch(`https://codeforces.com/api/${method}?${new URLSearchParams(query)}`, {
      signal: AbortSignal.timeout(15_000),
      cache: "no-store",
    });
  } catch (error) {
    const slow = error instanceof Error && error.name === "TimeoutError";
    throw new UserError(slow ? "Codeforces не отвечает." : "Нет связи с Codeforces.");
  }
  // Во время технических работ вместо JSON приходит HTML-страница.
  const json = (await response.json().catch(() => {
    throw new UserError("Codeforces временно недоступен.");
  })) as { status?: string; comment?: string; result?: unknown };
  if (json.status !== "OK") {
    throw new UserError(
      json.comment?.includes("not found")
        ? "Хэндл не найден на Codeforces."
        : "Codeforces вернул ошибку. Попробуй позже.",
    );
  }
  return Array.isArray(json.result) ? json.result : [];
}

export interface CodeforcesResult {
  added: number;
  rating: number | null;
  /** Есть что пересчитать: новые задачи или другой рейтинг. */
  changed: boolean;
}

/**
 * Переносит принятые решения в журнал. null: хэндл не задан или с прошлой
 * попытки прошло меньше десяти минут (если не force).
 */
export async function syncCodeforces(
  db: Client,
  now: Date,
  { force = false, pageDelay = 2000 } = {},
): Promise<CodeforcesResult | null> {
  const settings = await readSettings(db);
  const handle = settings.cfHandle;
  if (!handle) return null;
  const attempt = await getMeta(db, "cf_attempt");
  if (!force && attempt && now.getTime() - Date.parse(attempt) < INTERVAL_MS) return null;
  await setMeta(db, "cf_attempt", now.toISOString());

  const dayOf = (instant: Date) => gameDay(wallIn(zoneOf(settings), instant), settings.dayEndMinutes);
  const first = (await db.execute("SELECT min(date) AS day FROM days")).rows[0]?.day;
  // Решённое до начала игры в историю не попадает.
  const firstDay = first ? String(first) : dayOf(now);
  // Запас в три дня покрывает посылки, которые долго проверялись.
  const since = settings.cfSyncedAt ? Date.parse(settings.cfSyncedAt) - 3 * 86_400_000 : 0;

  const user = (await call("user.info", { handles: handle }))[0] as { rating?: unknown } | undefined;
  // У пользователя без рейтинговых раундов поля rating нет.
  const rating = typeof user?.rating === "number" ? user.rating : null;
  const solves: Solve[] = [];
  for (let page = 0; page < MAX_PAGES; page++) {
    // API разрешает один запрос в две секунды.
    await new Promise((resolve) => setTimeout(resolve, pageDelay));
    const batch = await call("user.status", { handle, from: String(page * PAGE + 1), count: String(PAGE) });
    solves.push(...batch.flatMap((s) => parseSolve(s) ?? []));
    const oldest = (batch.at(-1) as { creationTimeSeconds?: unknown } | undefined)?.creationTimeSeconds;
    if (batch.length < PAGE || typeof oldest !== "number") break;
    if (oldest * 1000 < since || dayOf(new Date(oldest * 1000)) < firstDay) break;
  }
  // От старых к новым: задача засчитывается в день первого решения.
  solves.sort((a, b) => a.solvedAt.getTime() - b.solvedAt.getTime());

  return exclusive(async () => {
    const tx = await db.transaction("write");
    try {
      const fresh = await readSettings(tx);
      // Пока шли запросы, пользователь мог сменить хэндл.
      if (fresh.cfHandle !== handle) return null;
      let added = 0;
      for (const s of solves) {
        const day = dayOf(s.solvedAt);
        if (day < firstDay) continue;
        const row = await tx.execute({
          sql: `INSERT OR IGNORE INTO entries
                (date, item_id, category_id, amount, source, external_id, created_at, platform, title, url, rating, topic)
                VALUES (?, ?, 'agi', 1, 'codeforces', ?, ?, 'Codeforces', ?, ?, ?, ?)`,
          args: [day, ITEM.solved, s.key, s.solvedAt.toISOString(), s.title, s.url, s.rating, s.topic],
        });
        added += row.rowsAffected;
      }
      const session = { tx, now, settings: fresh, wall: "", today: "" };
      await patchSettings(session, { cfRating: rating, cfSyncedAt: now.toISOString() });
      await tx.commit();
      return { added, rating, changed: added > 0 || rating !== fresh.cfRating };
    } finally {
      tx.close();
    }
  });
}
