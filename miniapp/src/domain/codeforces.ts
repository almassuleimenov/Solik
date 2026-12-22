/** Принятое решение из user.status. */
export interface Solve {
  key: string;
  title: string;
  url: string;
  solvedAt: Date;
  rating: number | null;
  topic: string | null;
}

export const codeforcesKey = (contest: number, index: string) => `cf:${contest}-${index.toUpperCase()}`;

/** Ключ задачи из ссылки любого вида: contest, problemset или gym. */
export function codeforcesKeyFromUrl(text: string): string | null {
  if (!URL.canParse(text.trim())) return null;
  const url = new URL(text.trim());
  if (url.hostname !== "codeforces.com" && !url.hostname.endsWith(".codeforces.com")) return null;
  const match =
    /^\/(?:contest|gym)\/(\d+)\/problem\/(\w+)/.exec(url.pathname) ??
    /^\/problemset\/problem\/(\d+)\/(\w+)/.exec(url.pathname);
  return match ? codeforcesKey(Number(match[1]), match[2]!) : null;
}

/** null, если посылка не принята, ответ неполон или у задачи нет контеста. */
export function parseSolve(json: unknown): Solve | null {
  const s = json as {
    verdict?: unknown;
    creationTimeSeconds?: unknown;
    problem?: { contestId?: unknown; index?: unknown; name?: unknown; rating?: unknown; tags?: unknown };
  } | null;
  const p = s?.problem;
  if (s?.verdict !== "OK" || !p || typeof s.creationTimeSeconds !== "number") return null;
  if (typeof p.contestId !== "number" || typeof p.index !== "string") return null;
  const tags = Array.isArray(p.tags) ? p.tags.filter((t) => typeof t === "string") : [];
  return {
    key: codeforcesKey(p.contestId, p.index),
    title: `${p.contestId}${p.index}. ${typeof p.name === "string" ? p.name : ""}`.trim(),
    url: `https://codeforces.com/${p.contestId >= 100_000 ? "gym" : "contest"}/${p.contestId}/problem/${p.index}`,
    solvedAt: new Date(s.creationTimeSeconds * 1000),
    rating: typeof p.rating === "number" ? p.rating : null,
    topic: tags.length ? tags.join(", ") : null,
  };
}
