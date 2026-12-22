import { after } from "next/server";
import { actionSchema } from "@/server/actions";
import { accessProblem } from "@/server/auth";
import { database } from "@/server/db";
import { denied, failure } from "@/server/respond";
import { runAction } from "@/server/service";

export const maxDuration = 60;

export async function POST(request: Request) {
  const problem = accessProblem(request);
  if (problem) return denied(problem);
  try {
    const action = actionSchema.parse(await request.json());
    const timezone = request.headers.get("x-timezone") ?? undefined;
    const { state, result, afterwards } = await runAction(await database(), action, new Date(), timezone);
    after(afterwards);
    return Response.json({ state, result }, { headers: { "cache-control": "no-store" } });
  } catch (error) {
    return failure(error);
  }
}
