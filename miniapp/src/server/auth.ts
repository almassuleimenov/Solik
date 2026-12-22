import { createHash, createHmac, timingSafeEqual } from "node:crypto";

const MAX_AGE_SECONDS = 24 * 60 * 60;

/** Сравнение секретов без утечки по времени. */
export function sameSecret(given: string, expected: string): boolean {
  const digest = (s: string) => createHash("sha256").update(s).digest();
  return expected.length > 0 && timingSafeEqual(digest(given), digest(expected));
}

export type InitDataCheck = { user: number } | { problem: "signature" | "expired" };

/** Токен из переменных. Пробел или перенос строки при вставке ломает подпись. */
export const botToken = () => (process.env.TELEGRAM_BOT_TOKEN ?? "").trim();

/**
 * Проверяет подпись initData и возвращает id пользователя Telegram.
 * https://core.telegram.org/bots/webapps#validating-data-received-via-the-mini-app
 */
export function verifyInitData(initData: string, token: string, now: Date): InitDataCheck {
  const params = new URLSearchParams(initData);
  const hash = params.get("hash");
  if (!hash || !token) return { problem: "signature" };
  params.delete("hash");
  const check = [...params].map(([k, v]) => `${k}=${v}`).sort().join("\n");
  const secret = createHmac("sha256", "WebAppData").update(token).digest();
  if (!sameSecret(hash, createHmac("sha256", secret).update(check).digest("hex"))) return { problem: "signature" };
  const age = now.getTime() / 1000 - Number(params.get("auth_date"));
  if (!(age > -300 && age < MAX_AGE_SECONDS)) return { problem: "expired" };
  try {
    const user = JSON.parse(params.get("user") ?? "null") as { id?: unknown } | null;
    return typeof user?.id === "number" ? { user: user.id } : { problem: "signature" };
  } catch {
    return { problem: "signature" };
  }
}

/** Владелец приложения. Доступ есть только у него. */
export const ownerId = () => Number(process.env.OWNER_TELEGRAM_ID ?? 0);

/**
 * Почему запрос не от владельца; null — доступ есть. Свой ID человек видит
 * только после проверки подписи, чужих данных в ответах нет.
 */
export function accessProblem(request: Request): string | null {
  // Только для разработки в обычном браузере; в production-сборке не работает.
  if (process.env.NODE_ENV === "development" && process.env.DEV_WITHOUT_TELEGRAM === "1") return null;
  const header = request.headers.get("authorization") ?? "";
  if (!header.startsWith("tma ") || header.length < 5) return "Открой Систему из чата с ботом в Telegram.";
  if (!botToken()) return "На сервере не задан TELEGRAM_BOT_TOKEN. Добавь его в Vercel и сделай Redeploy.";
  const check = verifyInitData(header.slice(4), botToken(), new Date());
  if ("problem" in check) {
    return check.problem === "expired"
      ? "Доступ истёк. Закрой приложение и открой его снова из чата."
      : "Подпись Telegram не совпала: TELEGRAM_BOT_TOKEN на сервере не от этого бота. Исправь его в Vercel и сделай Redeploy.";
  }
  if (check.user === ownerId()) return null;
  return process.env.OWNER_TELEGRAM_ID?.trim()
    ? `Это личное приложение, у него другой владелец. Твой Telegram ID: ${check.user}.`
    : `Владелец ещё не задан. Твой Telegram ID: ${check.user}. Впиши его в Vercel как OWNER_TELEGRAM_ID и сделай Redeploy.`;
}

export const hasBearer = (request: Request, secret: string | undefined) =>
  sameSecret(request.headers.get("authorization") ?? "", secret ? `Bearer ${secret}` : "");
