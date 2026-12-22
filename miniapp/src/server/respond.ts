import { ZodError } from "zod";
import { ConfigError, UserError } from "./errors";

/** Ошибка → ответ. Подробности остаются в журнале сервера. */
export function failure(error: unknown): Response {
  if (error instanceof UserError) return Response.json({ error: error.message }, { status: 400 });
  if (error instanceof ZodError || error instanceof SyntaxError) {
    return Response.json({ error: "Проверь введённые данные." }, { status: 400 });
  }
  console.error(error);
  if (error instanceof ConfigError) return Response.json({ error: error.message }, { status: 503 });
  // Только код: в тексте чужой ошибки могут быть данные или ключи.
  const { code, name } = (error ?? {}) as { code?: unknown; name?: unknown };
  const mark = [code, name].find((v) => typeof v === "string" && /^\w{1,40}$/.test(v)) ?? "нет кода";
  return Response.json({ error: `Сервер не справился с запросом (${mark}). Подробности в логах Vercel.` }, { status: 500 });
}

export const denied = (error = "Нет доступа.") => Response.json({ error }, { status: 401 });
