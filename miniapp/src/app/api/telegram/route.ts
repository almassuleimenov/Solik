import { sameSecret } from "@/server/auth";
import { database } from "@/server/db";
import { denied, failure } from "@/server/respond";
import { handleUpdate } from "@/server/service";

export const maxDuration = 60;

export async function POST(request: Request) {
  const secret = request.headers.get("x-telegram-bot-api-secret-token") ?? "";
  if (!sameSecret(secret, process.env.TELEGRAM_WEBHOOK_SECRET ?? "")) return denied();
  try {
    await handleUpdate(await database(), await request.json(), new Date());
    return Response.json({ ok: true });
  } catch (error) {
    // 500 — просьба Telegram повторить: запись не должна потеряться.
    return failure(error);
  }
}
