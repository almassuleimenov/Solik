import { z } from "zod";

const minuteOfDay = z.number().int().min(0).max(1439);
const text = (max: number) => z.string().trim().max(max);

export const CURRENCIES = ["KZT", "USD", "KRW"] as const;

/**
 * Настройки лежат одним JSON, поэтому новое поле не требует миграции. У
 * каждого поля есть catch: испорченное значение заменяется обычным, а не
 * роняет приложение. Имена полей совпадают с версией для iPhone.
 */
export const settingsSchema = z.object({
  nickname: text(40).min(1).catch("Игрок"),
  avatarBase64: z.string().max(400_000).nullable().catch(null),
  /** Конец игрового дня, минуты от полуночи. */
  dayEndMinutes: z.number().int().min(0).max(720).catch(240),
  /** Пояс телефона: по нему сервер понимает, когда наступило утро. */
  timezone: z.string().max(64).catch(""),
  notificationsEnabled: z.boolean().catch(true),
  morningMinutes: minuteOfDay.catch(480),
  eveningMinutes: minuteOfDay.catch(1260),
  weeklyMinutes: minuteOfDay.catch(1200),
  /** Закреплённое сообщение с уровнем и остатком: замена виджету. */
  statusMessage: z.boolean().catch(true),
  cfHandle: text(40).catch(""),
  cfRating: z.number().int().nullable().catch(null),
  cfSyncedAt: z.string().nullable().catch(null),
  healthEnabled: z.boolean().catch(false),
  currency: z.enum(CURRENCIES).catch("KZT"),
  usdRate: z.number().positive().catch(500),
  krwRate: z.number().positive().catch(0.35),
  monthIncomeGoalKzt: z.number().min(0).catch(0),
  yearIncomeGoalKzt: z.number().min(0).catch(0),
  restDaysPerWeek: z.number().int().min(0).max(6).catch(1),
  /** Время «Ложусь спать», пока не отмечен подъём (показания часов). */
  pendingBedAt: z
    .string()
    .transform((s) => s.slice(0, 16))
    .nullable()
    .catch(null),
  /** До какого уровня уже показаны поздравления. */
  celebratedLevel: z.number().int().min(1).catch(1),
  lastWeeklyBackup: z.string().nullable().catch(null),
  /** Последний проваленный день, о котором Система уже предупредила. */
  warnedOn: z.string().nullable().catch(null),
  welcomed: z.boolean().catch(false),
});

export type Settings = z.infer<typeof settingsSchema>;
export const DEFAULT_SETTINGS: Settings = settingsSchema.parse({});
export const parseSettings = (value: unknown): Settings => settingsSchema.catch(DEFAULT_SETTINGS).parse(value);

export const rateToKzt = (settings: Settings, currency: string) =>
  currency === "USD" ? settings.usdRate : currency === "KRW" ? settings.krwRate : 1;
