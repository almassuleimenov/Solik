import { createHash, randomBytes } from "node:crypto";
import { z } from "zod";
import { BOSS_METRICS, BOSS_PERIODS, metricById, periodBounds } from "@/domain/bosses";
import { BEDTIME_UNIT, CATEGORY_IDS, ITEM } from "@/domain/catalog";
import { codeforcesKeyFromUrl } from "@/domain/codeforces";
import { countDays } from "@/domain/format";
import { CURRENCIES, parseSettings, rateToKzt, type Settings } from "@/domain/settings";
import { isDay, isWall, minutesBetween, weekOf, type Day } from "@/domain/time";
import { BACKUP_KINDS, parseBackup, restoreRows, saveBackup, type BackupKind } from "./backup";
import { UserError } from "./errors";
import { patchSettings, refreshNorms, setMeta, type Session } from "./store";

const day = z.string().refine(isDay, "Неверная дата");
const wall = z.string().refine(isWall, "Неверное время");
const id = z.number().int().positive();
const text = (max: number) => z.string().trim().max(max);
const name = text(60).min(1);
const amount = z.number().positive().max(1_000_000);
const optionalText = (max: number) => text(max).optional();

/** Поля настроек, которые меняет сам пользователь. */
const EDITABLE = [
  "nickname", "avatarBase64", "dayEndMinutes", "notificationsEnabled", "morningMinutes", "eveningMinutes",
  "weeklyMinutes", "statusMessage", "cfHandle", "healthEnabled", "currency", "usdRate", "krwRate",
  "monthIncomeGoalKzt", "yearIncomeGoalKzt", "restDaysPerWeek", "welcomed",
] as const satisfies readonly (keyof Settings)[];
export type SettingsPatch = Partial<Pick<Settings, (typeof EDITABLE)[number]>>;

const entryRow = z.object({
  id, date: day, itemId: text(60).min(1), categoryId: z.enum(CATEGORY_IDS), amount, source: text(20),
  createdAt: text(40), externalId: optionalText(120), platform: optionalText(40), title: optionalText(300),
  url: optionalText(500), rating: z.number().int().optional(), topic: optionalText(300),
  activity: optionalText(60), subjectId: id.optional(), projectId: id.optional(),
});
const incomeRow = z.object({
  id, date: day, amountMinor: z.number().int().positive(), currency: z.enum(CURRENCIES),
  rateToKzt: z.number().positive(), client: text(120), note: text(300),
});

export const actionSchema = z.discriminatedUnion("type", [
  z.object({ type: z.literal("load") }),
  z.object({
    type: z.literal("addEntry"), day, itemId: text(60).min(1), amount,
    activity: optionalText(60), subjectId: id.optional(), projectId: id.optional(),
  }),
  z.object({
    type: z.literal("addProblem"), day, platform: text(40).min(1), title: text(300), url: text(500),
    rating: z.number().int().min(0).max(5000).optional(), topic: text(300),
  }),
  z.object({ type: z.literal("deleteEntry"), id }),
  z.object({ type: z.literal("restoreEntry"), entry: entryRow }),
  z.object({ type: z.literal("setNote"), day, note: text(500) }),
  z.object({ type: z.literal("setRest"), day, rest: z.boolean() }),
  z.object({ type: z.literal("goToBed") }),
  z.object({ type: z.literal("wakeUp") }),
  z.object({ type: z.literal("logSleep"), bedAt: wall, wakeAt: wall }),
  z.object({ type: z.literal("deleteSleep"), day }),
  z.object({
    type: z.literal("addIncome"), day, amount: z.number().positive().max(1e12), currency: z.enum(CURRENCIES),
    client: text(120), note: text(300),
  }),
  z.object({ type: z.literal("deleteIncome"), id }),
  z.object({ type: z.literal("restoreIncome"), income: incomeRow }),
  z.object({
    type: z.literal("saveReflection"), period: z.string().regex(/^\d{4}-(W\d{2}|\d{2})$/),
    wentWell: text(4000), wentWrong: text(4000), change: text(4000),
  }),
  z.object({ type: z.literal("updateSettings"), patch: z.record(z.string(), z.unknown()) }),
  z.object({
    type: z.literal("updateCategory"), id: z.enum(CATEGORY_IDS), enabled: z.boolean().optional(),
    xpWeight: z.number().min(0.1).max(5).optional(), anyItem: z.boolean().optional(),
  }),
  z.object({
    type: z.literal("updateItem"), id: text(60), target: amount.optional(), enabled: z.boolean().optional(),
    archived: z.boolean().optional(),
  }),
  z.object({ type: z.literal("addItem"), name, unit: z.enum(["раз", "мин", "км"]), target: amount }),
  z.object({ type: z.literal("addCatalog"), table: z.enum(["subjects", "projects"]), name }),
  z.object({ type: z.literal("archiveCatalog"), table: z.enum(["subjects", "projects"]), id }),
  z.object({
    type: z.literal("createBoss"), title: text(120).min(1),
    metric: z.enum(BOSS_METRICS.map((m) => m.id)), unit: text(30),
    startValue: z.number(), targetValue: z.number(), period: z.enum(BOSS_PERIODS.map((p) => p.id)),
    deadline: day, rewardXp: z.number().int().min(0).max(100_000), rewardTitle: text(60),
  }),
  z.object({ type: z.literal("setBossValue"), id, value: z.number() }),
  z.object({ type: z.literal("deleteBoss"), id }),
  z.object({ type: z.literal("ackEvents"), ids: z.array(id).max(200) }),
  z.object({ type: z.literal("createHealthToken") }),
  z.object({ type: z.literal("listBackups") }),
  z.object({ type: z.literal("restoreBackup"), id }),
  z.object({ type: z.literal("importBackup"), data: z.string() }),
  z.object({ type: z.literal("resetProgress") }),
  // Эти два ходят в сеть, поэтому выполняются вне транзакции: см. service.ts.
  z.object({ type: z.literal("sendBackup"), id: id.optional() }),
  z.object({ type: z.literal("syncCodeforces") }),
]);
export type Action = z.infer<typeof actionSchema>;
export type ActionOf<T extends Action["type"]> = Extract<Action, { type: T }>;

export interface BackupInfo {
  id: number;
  label: string;
  createdAt: string;
}

export const hashToken = (token: string) => createHash("sha256").update(token).digest("hex");

/** Прошлое дописывать можно, будущее — нет. */
async function assertLived({ tx, today }: Session, date: Day) {
  const known = await tx.execute({ sql: "SELECT 1 FROM days WHERE date = ? AND date <= ?", args: [date, today] });
  if (!known.rows.length) throw new UserError("Этот день записать нельзя: он ещё не наступил или был до начала игры.");
}

export async function addEntry(session: Session, a: Omit<ActionOf<"addEntry">, "type">): Promise<void> {
  await assertLived(session, a.day);
  const item = (await session.tx.execute({ sql: "SELECT category_id, unit FROM quest_items WHERE id = ?", args: [a.itemId] }))
    .rows[0];
  if (!item || item.unit === BEDTIME_UNIT) throw new UserError("Такого пункта больше нет. Обнови экран.");
  await session.tx.execute({
    sql: `INSERT INTO entries (date, item_id, category_id, amount, created_at, activity, subject_id, project_id)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
    args: [
      a.day, a.itemId, item.category_id!, a.amount, session.now.toISOString(),
      a.activity || null, a.subjectId ?? null, a.projectId ?? null,
    ],
  });
}

/** Сон относится к дню пробуждения: так квест можно закрыть, пока день идёт. */
export async function logSleep({ tx }: Session, bedAt: string, wakeAt: string, source = "manual"): Promise<void> {
  const length = minutesBetween(bedAt, wakeAt);
  if (length <= 0 || length > 24 * 60) throw new UserError("Проверь время: подъём должен быть позже отбоя.");
  await tx.execute({
    sql: `INSERT INTO sleep_logs (date, bed_at, wake_at, source) VALUES (?, ?, ?, ?)
          ON CONFLICT (date) DO UPDATE SET bed_at = excluded.bed_at, wake_at = excluded.wake_at, source = excluded.source`,
    args: [wakeAt.slice(0, 10), `${bedAt}:00.000`, `${wakeAt}:00.000`, source],
  });
}

async function updateRow(
  { tx }: Session,
  table: string,
  rowId: string | number,
  values: Record<string, string | number | boolean | undefined>,
) {
  const changes = Object.entries(values).filter(([, v]) => v !== undefined);
  if (!changes.length) return;
  // Имена столбцов заданы в коде ниже и от пользователя не приходят.
  await tx.execute({
    sql: `UPDATE ${table} SET ${changes.map(([k]) => `${k} = ?`).join(", ")} WHERE id = ?`,
    args: [...changes.map(([, v]) => (typeof v === "boolean" ? Number(v) : v!)), rowId],
  });
}

const insertRow = async ({ tx }: Session, table: string, row: Record<string, unknown>) => {
  const names = Object.keys(row).filter((k) => row[k] !== undefined);
  await tx.execute({
    sql: `INSERT OR IGNORE INTO ${table} (${names.map((n) => n.replace(/[A-Z]/g, (c) => `_${c.toLowerCase()}`)).join(", ")})
          VALUES (${names.map(() => "?").join(", ")})`,
    args: names.map((n) => row[n] as string | number),
  });
};

async function replaceAll(session: Session, source: string) {
  const tables = parseBackup(source);
  await saveBackup(session.tx, "before-import", session.now);
  const { timezone } = session.settings;
  await restoreRows(session.tx, tables);
  const row = (await session.tx.execute("SELECT value FROM settings WHERE key = 'app'")).rows[0];
  // Пояс берём у телефона, время синхронизации в старых копиях без пояса.
  await patchSettings(session, {
    ...parseSettings(row ? JSON.parse(String(row.value)) : {}),
    timezone,
    cfSyncedAt: null,
    welcomed: true,
  });
  await session.tx.execute("DELETE FROM events");
}

/** Выполняет действие внутри транзакции. Возвращаемое значение уходит клиенту. */
export async function perform(session: Session, a: Action): Promise<unknown> {
  const { tx, today, now } = session;
  const iso = now.toISOString();
  switch (a.type) {
    case "load":
    case "sendBackup":
    case "syncCodeforces":
      return;
    case "addEntry":
      return addEntry(session, a);
    case "addProblem": {
      await assertLived(session, a.day);
      if (a.url && !/^https?:\/\//i.test(a.url)) throw new UserError("Ссылка должна начинаться с https://");
      const added = await tx.execute({
        sql: `INSERT OR IGNORE INTO entries
              (date, item_id, category_id, amount, created_at, external_id, platform, title, url, rating, topic)
              VALUES (?, ?, 'agi', 1, ?, ?, ?, ?, ?, ?, ?)`,
        // Ссылка превращается в тот же ключ, что у синхронизации: без дублей.
        args: [
          a.day, ITEM.solved, iso, codeforcesKeyFromUrl(a.url), a.platform,
          a.title || null, a.url || null, a.rating ?? null, a.topic || null,
        ],
      });
      if (!added.rowsAffected) throw new UserError("Эта задача уже засчитана.");
      return;
    }
    case "deleteEntry":
      return void (await tx.execute({ sql: "DELETE FROM entries WHERE id = ?", args: [a.id] }));
    case "restoreEntry":
      await assertLived(session, a.entry.date);
      return insertRow(session, "entries", a.entry);
    case "setNote":
      await assertLived(session, a.day);
      return void (await tx.execute({ sql: "UPDATE days SET note = ? WHERE date = ?", args: [a.note, a.day] }));
    case "setRest": {
      if (a.day < today) throw new UserError("Отдых нельзя отметить задним числом.");
      if (a.rest) {
        const { monday, sunday } = weekOf(a.day);
        const taken = await tx.execute({
          sql: "SELECT count(*) AS n FROM days WHERE is_rest = 1 AND date BETWEEN ? AND ? AND date <> ?",
          args: [monday, sunday, a.day],
        });
        const limit = session.settings.restDaysPerWeek;
        if (Number(taken.rows[0]!.n) >= limit) {
          throw new UserError(`На этой неделе отдых уже использован: лимит ${countDays(limit)}.`);
        }
      }
      return void (await tx.execute({
        sql: "INSERT INTO days (date, is_rest) VALUES (?, ?) ON CONFLICT (date) DO UPDATE SET is_rest = excluded.is_rest",
        args: [a.day, Number(a.rest)],
      }));
    }
    case "goToBed":
      await patchSettings(session, { pendingBedAt: session.wall });
      return session.wall;
    case "wakeUp": {
      const bed = session.settings.pendingBedAt;
      if (!bed) throw new UserError("Отбой не отмечен. Запиши сон вручную.");
      await logSleep(session, bed, session.wall);
      return patchSettings(session, { pendingBedAt: null });
    }
    case "logSleep":
      await assertLived(session, a.wakeAt.slice(0, 10));
      await logSleep(session, a.bedAt, a.wakeAt);
      if (a.wakeAt.startsWith(today)) await patchSettings(session, { pendingBedAt: null });
      return;
    case "deleteSleep":
      return void (await tx.execute({ sql: "DELETE FROM sleep_logs WHERE date = ?", args: [a.day] }));
    case "addIncome":
      if (a.day > today) throw new UserError("Доход нельзя записать на будущее.");
      return insertRow(session, "incomes", {
        date: a.day, amountMinor: Math.round(a.amount * 100), currency: a.currency,
        rateToKzt: rateToKzt(session.settings, a.currency), client: a.client, note: a.note,
      });
    case "deleteIncome":
      return void (await tx.execute({ sql: "DELETE FROM incomes WHERE id = ?", args: [a.id] }));
    case "restoreIncome":
      return insertRow(session, "incomes", a.income);
    case "saveReflection":
      return void (await tx.execute({
        sql: `INSERT INTO reflections (period, went_well, went_wrong, change, updated_at) VALUES (?, ?, ?, ?, ?)
              ON CONFLICT (period) DO UPDATE SET went_well = excluded.went_well, went_wrong = excluded.went_wrong,
              change = excluded.change, updated_at = excluded.updated_at`,
        args: [a.period, a.wentWell, a.wentWrong, a.change, iso],
      }));
    case "updateSettings": {
      const patch: Record<string, unknown> = {};
      for (const key of EDITABLE) if (key in a.patch) patch[key] = a.patch[key];
      const next = parseSettings({ ...session.settings, ...patch });
      // Схема заменяет неверное значение обычным; здесь это ошибка ввода.
      for (const [key, value] of Object.entries(patch)) {
        const given = typeof value === "string" ? value.trim() : value;
        if (next[key as keyof Settings] !== given) throw new UserError("Проверь значение: оно вне допустимых границ.");
      }
      if (next.cfHandle !== session.settings.cfHandle) {
        next.cfRating = null;
        next.cfSyncedAt = null;
        await setMeta(tx, "cf_attempt", null);
      }
      return patchSettings(session, next);
    }
    case "updateCategory":
      await updateRow(session, "categories", a.id, { enabled: a.enabled, xp_weight: a.xpWeight, any_item: a.anyItem });
      return refreshNorms(tx, today);
    case "updateItem":
      await updateRow(session, "quest_items", a.id, { target: a.target, enabled: a.enabled, archived: a.archived });
      return refreshNorms(tx, today);
    case "addItem":
      await tx.execute({
        sql: `INSERT INTO quest_items (id, category_id, name, unit, target, sort)
              VALUES (?, 'str', ?, ?, ?, (SELECT count(*) FROM quest_items))`,
        args: [`custom_${randomBytes(6).toString("hex")}`, a.name, a.unit, a.target],
      });
      return refreshNorms(tx, today);
    case "addCatalog":
      return insertRow(session, a.table, { name: a.name });
    case "archiveCatalog":
      return updateRow(session, a.table, a.id, { archived: true });
    case "createBoss": {
      if (a.targetValue <= a.startValue) throw new UserError("Цель должна быть больше текущего значения.");
      if (a.deadline < today) throw new UserError("Дедлайн уже прошёл.");
      const metric = metricById(a.metric);
      return insertRow(session, "bosses", {
        title: a.title, metric: a.metric, unit: metric.id === "manual" ? a.unit : metric.unit,
        startValue: a.startValue, manualValue: a.startValue, targetValue: a.targetValue, period: a.period,
        // «Доход за месяц» считает и то, что заработано до создания цели.
        startDate: metric.accumulated ? periodBounds(a.period, today).first : today,
        deadline: a.deadline, rewardXp: a.rewardXp, rewardTitle: a.rewardTitle,
      });
    }
    case "setBossValue":
      return updateRow(session, "bosses", a.id, { manual_value: a.value });
    case "deleteBoss":
      return void (await tx.execute({ sql: "DELETE FROM bosses WHERE id = ?", args: [a.id] }));
    case "ackEvents":
      for (const eventId of a.ids) await tx.execute({ sql: "DELETE FROM events WHERE id = ?", args: [eventId] });
      return;
    case "createHealthToken": {
      const token = randomBytes(24).toString("base64url");
      await setMeta(tx, "health_token", hashToken(token));
      await patchSettings(session, { healthEnabled: true });
      return token;
    }
    case "listBackups": {
      const { rows } = await tx.execute("SELECT id, kind, created_at FROM backups ORDER BY id DESC");
      return rows.map<BackupInfo>((r) => ({
        id: Number(r.id), label: BACKUP_KINDS[r.kind as BackupKind].label, createdAt: String(r.created_at),
      }));
    }
    case "restoreBackup": {
      const row = (await tx.execute({ sql: "SELECT data FROM backups WHERE id = ?", args: [a.id] })).rows[0];
      if (!row) throw new UserError("Этой копии уже нет.");
      return replaceAll(session, String(row.data));
    }
    case "importBackup":
      return replaceAll(session, a.data);
    case "resetProgress":
      await saveBackup(tx, "before-reset", now);
      // Настройки, нормы и справочники остаются.
      for (const table of [
        "entries", "incomes", "sleep_logs", "bosses", "titles", "reflections", "day_norms", "days", "events",
        "sent_notifications",
      ]) {
        await tx.execute(`DELETE FROM ${table}`);
      }
      return patchSettings(session, { celebratedLevel: 1, pendingBedAt: null, warnedOn: null });
  }
}
