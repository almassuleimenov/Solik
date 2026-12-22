import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createClient, type Client } from "@libsql/client";
import { onTestFinished, vi } from "vitest";
import { ITEM } from "@/domain/catalog";
import { addDays } from "@/domain/time";
import type { World } from "@/domain/world";
import { perform, type Action } from "@/server/actions";
import { saveBackup } from "@/server/backup";
import { migrate } from "@/server/schema";
import { transact, type TransactOptions } from "@/server/store";

/** Временная база в файле: у libSQL транзакция в памяти теряет данные. */
export async function tempDb(): Promise<Client> {
  const dir = mkdtempSync(join(tmpdir(), "sistema-"));
  const db = createClient({ url: `file:${join(dir, "test.db").replaceAll("\\", "/")}` });
  await migrate(db, () => saveBackup(db, "before-migration", new Date()));
  onTestFinished(() => {
    db.close();
    try {
      rmSync(dir, { recursive: true, force: true });
    } catch {
      // Windows отпускает файл базы не сразу; временную папку почистит система.
    }
  });
  return db;
}

/** Сервер без HTTP: настоящая база и управляемые часы по UTC. */
export class TestApp {
  now = new Date("2026-03-02T12:00Z");
  constructor(readonly db: Client) {}
  static create = async () => new TestApp(await tempDb());

  at(wall: string) {
    this.now = new Date(`${wall}Z`);
    return this;
  }
  run(action: Action, options: Partial<TransactOptions> = {}) {
    return transact(this.db, { now: this.now, timezone: "UTC", ...options }, (s) => perform(s, action));
  }
  world = async (): Promise<World> => (await this.run({ type: "load" })).world;
  add = (itemId: string, amount: number, day = this.now.toISOString().slice(0, 10)) =>
    this.run({ type: "addEntry", day, itemId, amount });

  /** Закрывает все квесты дня ровно по норме. */
  async complete(day: string) {
    const world = await this.world();
    for (const norm of world.normSets[world.normSetByDay[day]!]!) {
      if (norm.itemId === ITEM.bedtime) {
        await this.run({ type: "logSleep", bedAt: `${addDays(day, -1)}T23:00`, wakeAt: `${day}T07:00` });
      } else await this.add(norm.itemId, norm.target, day);
    }
  }
}

export interface Call {
  method: string;
  body: Record<string, unknown>;
}

/** Подменяет сеть: запоминает вызовы Telegram и отвечает за Codeforces. */
export function fakeNetwork(options: { telegram?: () => Response; codeforces?: (url: URL) => unknown } = {}): Call[] {
  const calls: Call[] = [];
  vi.stubEnv("TELEGRAM_BOT_TOKEN", "1:test");
  vi.stubEnv("OWNER_TELEGRAM_ID", "42");
  vi.stubEnv("APP_URL", "https://app.test");
  vi.stubGlobal("fetch", async (input: string, init?: RequestInit) => {
    const url = new URL(input);
    if (url.hostname === "codeforces.com") {
      const answer = options.codeforces?.(url);
      return answer instanceof Response ? answer : Response.json({ status: "OK", result: answer ?? [] });
    }
    const body = init?.body;
    calls.push({
      method: url.pathname.split("/").at(-1)!,
      body: body instanceof FormData ? Object.fromEntries(body) : JSON.parse(String(body)),
    });
    return options.telegram?.() ?? Response.json({ ok: true, result: { message_id: calls.length } });
  });
  onTestFinished(() => {
    vi.unstubAllGlobals();
    vi.unstubAllEnvs();
  });
  return calls;
}
