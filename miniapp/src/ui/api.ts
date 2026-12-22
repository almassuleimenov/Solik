import type { Action } from "@/server/actions";
import type { State } from "@/server/store";
import { webApp } from "./telegram";

/** Ошибка с текстом для пользователя. */
export class ApiError extends Error {
  constructor(
    message: string,
    readonly status: number,
  ) {
    super(message);
  }
}

let chain: Promise<unknown> = Promise.resolve();
/** Запросы идут по одному: ответы приходят в порядке нажатий. job не бросает. */
export function inOrder<T>(job: () => Promise<T>): Promise<T> {
  const run = chain.then(job);
  chain = run;
  return run;
}

let lastId = 0;
/** Отрицательные номера не пересекаются с номерами из базы. */
export const temporaryId = () => --lastId;

let loadedAt = 0;
export const dataAge = () => Date.now() - loadedAt;

export const deviceZone = () => Intl.DateTimeFormat().resolvedOptions().timeZone;

export async function request(action: Action): Promise<{ state: State; result: unknown }> {
  let response: Response;
  try {
    response = await fetch("/api/action", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        authorization: `tma ${webApp()?.initData ?? ""}`,
        "x-timezone": deviceZone(),
      },
      body: JSON.stringify(action),
    });
  } catch {
    throw new ApiError("Нет связи. Изменение не сохранено.", 0);
  }
  if (response.status === 401) {
    throw new ApiError(
      webApp() ? "Доступ истёк. Закрой приложение и открой его снова из чата." : "Открой Систему из чата с ботом в Telegram.",
      401,
    );
  }
  const json = (await response.json().catch(() => ({}))) as { state?: State; result?: unknown; error?: string };
  if (!response.ok || !json.state) throw new ApiError(json.error ?? "Сервер не ответил. Попробуй ещё раз.", response.status);
  loadedAt = Date.now();
  return { state: json.state, result: json.result };
}
