import { z } from "zod";
import { ITEM } from "@/domain/catalog";
import { isDay, isWall } from "@/domain/time";
import { logSleep } from "./actions";
import type { Session } from "./store";

// «Команды» на iPhone с русской локалью присылают «5,2» и пустые строки.
const number = z.preprocess(
  (v) => (typeof v === "string" ? (v.trim() ? Number(v.replace(/\s/g, "").replace(",", ".")) : undefined) : v),
  z.number().min(0).max(1_000_000).optional(),
);
// «2026-12-21T23:40:00+05:00»: нужны показания часов, пояс не важен.
const wall = z.preprocess(
  (v) => (typeof v === "string" ? v.trim().slice(0, 16) || undefined : v),
  z.string().refine(isWall).optional(),
);

/** Итоги дня из Apple Health: их присылает автоматизация в «Командах». */
export const healthSchema = z.object({
  date: z.preprocess((v) => (typeof v === "string" ? v.slice(0, 10) || undefined : v), z.string().refine(isDay).optional()),
  steps: number,
  runKm: number,
  gymMinutes: number,
  bedAt: wall,
  wakeAt: wall,
});

export async function applyHealth(session: Session, data: z.infer<typeof healthSchema>): Promise<number> {
  const { tx, today } = session;
  const day = data.date ?? today;
  let saved = 0;
  if (day <= today) {
    const totals = [[ITEM.steps, data.steps], [ITEM.runKm, data.runKm], [ITEM.gymMinutes, data.gymMinutes]] as const;
    for (const [item, amount] of totals) {
      if (!amount) continue;
      // Итог растёт весь день: строка обновляется, а не добавляется.
      await tx.execute({
        sql: `INSERT INTO entries (date, item_id, category_id, amount, source, external_id, created_at)
              VALUES (?, ?, 'str', ?, 'health', ?, ?)
              ON CONFLICT (external_id) DO UPDATE SET amount = excluded.amount`,
        args: [day, item, Math.round(amount * 100) / 100, `health:${item}:${day}`, session.now.toISOString()],
      });
      saved++;
    }
  }
  if (data.bedAt && data.wakeAt && data.wakeAt.slice(0, 10) <= today) {
    const known = await tx.execute({ sql: "SELECT source FROM sleep_logs WHERE date = ?", args: [data.wakeAt.slice(0, 10)] });
    // Введённое руками важнее автоматического.
    if (!known.rows.length || known.rows[0]!.source === "health") {
      await logSleep(session, data.bedAt, data.wakeAt, "health");
      saved++;
    }
  }
  return saved;
}
