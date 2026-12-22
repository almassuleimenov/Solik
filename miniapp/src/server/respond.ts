import { ZodError } from "zod";
import { UserError } from "./errors";

/** Ошибка → ответ. Подробности остаются в журнале сервера. */
export function failure(error: unknown): Response {
  if (error instanceof UserError) return Response.json({ error: error.message }, { status: 400 });
  if (error instanceof ZodError || error instanceof SyntaxError) {
    return Response.json({ error: "Проверь введённые данные." }, { status: 400 });
  }
  console.error(error);
  return Response.json({ error: "Сервер не справился с запросом. Попробуй ещё раз." }, { status: 500 });
}

export const denied = (error = "Нет доступа.") => Response.json({ error }, { status: 401 });
