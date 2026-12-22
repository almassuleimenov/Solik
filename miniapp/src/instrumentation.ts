/** Свой сервер вместо внешнего планировщика: SELF_CRON=1 (на Vercel не нужно). */
export async function register() {
  if (process.env.NEXT_RUNTIME !== "nodejs" || process.env.SELF_CRON !== "1") return;
  const { database } = await import("@/server/db");
  const { tick } = await import("@/server/service");
  let busy = false;
  setInterval(async () => {
    if (busy) return;
    busy = true;
    try {
      await tick(await database(), new Date());
    } catch (error) {
      console.error(error);
    } finally {
      busy = false;
    }
  }, 60_000);
}
