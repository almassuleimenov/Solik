import { after } from "next/server";
import { actionSchema } from "@/server/actions";
import { isOwnerRequest } from "@/server/auth";
import { database } from "@/server/db";
import { denied, failure } from "@/server/respond";
import { runAction } from "@/server/service";

export const maxDuration = 60;

export async function POST(request: Request) {
  if (!isOwnerRequest(request)) return denied();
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
