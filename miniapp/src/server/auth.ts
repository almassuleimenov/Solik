import { createHash, createHmac, timingSafeEqual } from "node:crypto";

const MAX_AGE_SECONDS = 24 * 60 * 60;

/** Сравнение секретов без утечки по времени. */
export function sameSecret(given: string, expected: string): boolean {
  const digest = (s: string) => createHash("sha256").update(s).digest();
  return expected.length > 0 && timingSafeEqual(digest(given), digest(expected));
}

/**
 * Проверяет подпись initData и возвращает id пользователя Telegram.
 * https://core.telegram.org/bots/webapps#validating-data-received-via-the-mini-app
 */
export function verifyInitData(initData: string, botToken: string, now: Date): number | null {
  const params = new URLSearchParams(initData);
  const hash = params.get("hash");
  if (!hash || !botToken) return null;
  params.delete("hash");
  const check = [...params].map(([k, v]) => `${k}=${v}`).sort().join("\n");
  const secret = createHmac("sha256", "WebAppData").update(botToken).digest();
  if (!sameSecret(hash, createHmac("sha256", secret).update(check).digest("hex"))) return null;
  const age = now.getTime() / 1000 - Number(params.get("auth_date"));
  if (!(age > -300 && age < MAX_AGE_SECONDS)) return null;
  try {
    const user = JSON.parse(params.get("user") ?? "null") as { id?: unknown } | null;
    return typeof user?.id === "number" ? user.id : null;
  } catch {
    return null;
  }
}

/** Владелец приложения. Доступ есть только у него. */
export const ownerId = () => Number(process.env.OWNER_TELEGRAM_ID ?? 0);

export function isOwnerRequest(request: Request): boolean {
  // Только для разработки в обычном браузере; в production-сборке не работает.
  if (process.env.NODE_ENV === "development" && process.env.DEV_WITHOUT_TELEGRAM === "1") return true;
  const header = request.headers.get("authorization") ?? "";
  if (!header.startsWith("tma ")) return false;
  const user = verifyInitData(header.slice(4), process.env.TELEGRAM_BOT_TOKEN ?? "", new Date());
  return user !== null && user === ownerId();
}

export const hasBearer = (request: Request, secret: string | undefined) =>
  sameSecret(request.headers.get("authorization") ?? "", secret ? `Bearer ${secret}` : "");
