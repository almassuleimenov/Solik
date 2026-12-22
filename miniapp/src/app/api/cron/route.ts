import { denied, failure } from "@/server/respond";
import { hasBearer } from "@/server/auth";
import { database } from "@/server/db";
import { tick } from "@/server/service";

export const maxDuration = 60;

/** Раз в минуту: напоминания, Codeforces, статус, еженедельная копия. */
export async function GET(request: Request) {
  if (!hasBearer(request, process.env.CRON_SECRET)) return denied();
  try {
    return Response.json(await tick(await database(), new Date()));
  } catch (error) {
    return failure(error);
  }
}
export const POST = GET;
