import { after } from "next/server";
import { hashToken } from "@/server/actions";
import { sameSecret } from "@/server/auth";
import { database } from "@/server/db";
import { applyHealth, healthSchema } from "@/server/health";
import { denied, failure } from "@/server/respond";
import { followUp } from "@/server/service";
import { getMeta, readSettings, transact } from "@/server/store";

/** Принимает итоги дня от автоматизации «Команд» на iPhone. */
export async function POST(request: Request) {
  const token = /^Bearer (.{20,})$/.exec(request.headers.get("authorization") ?? "")?.[1];
  if (!token) return denied();
  try {
    const db = await database();
    if (!sameSecret(hashToken(token), (await getMeta(db, "health_token")) ?? "")) return denied();
    if (!(await readSettings(db)).healthEnabled) return Response.json({ error: "Выключено в настройках." }, { status: 403 });
    const data = healthSchema.parse(await request.json());
    const outcome = await transact(db, { now: new Date() }, (s) => applyHealth(s, data));
    after(() => followUp(db, outcome, false));
    return Response.json({ saved: outcome.result });
  } catch (error) {
    return failure(error);
  }
}
