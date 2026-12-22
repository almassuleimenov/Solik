import { ITEM } from "./catalog";
import { incomeKzt, totalOf, type World } from "./world";

export interface TitleDefinition {
  id: string;
  name: string;
  description: string;
  goal: number;
  value: (world: World) => number;
}

const solved = (w: World) => totalOf(w, ITEM.solved);
const beaten = (w: World) => w.bosses.filter((b) => b.defeatedOn).length;
const earlyNights = (w: World) =>
  [...w.game.days.values()].filter((d) => d.categories.some((c) => c.id === "vit" && c.isDone)).length;

/** Встроенные титулы. id не менять: по ним хранятся уже полученные. */
export const TITLES: TitleDefinition[] = [
  { id: "first_day", name: "Пробудившийся", description: "Закрыть первый день полностью", goal: 1, value: (w) => w.game.completedDays },
  { id: "streak_7", name: "Несломленный", description: "Стрик 7 дней", goal: 7, value: (w) => w.game.bestStreak },
  { id: "streak_30", name: "Неудержимый", description: "Стрик 30 дней", goal: 30, value: (w) => w.game.bestStreak },
  { id: "streak_100", name: "Монарх дисциплины", description: "Стрик 100 дней", goal: 100, value: (w) => w.game.bestStreak },
  { id: "solved_100", name: "Искатель решений", description: "100 решённых задач", goal: 100, value: solved },
  { id: "solved_500", name: "Охотник за задачами", description: "500 решённых задач", goal: 500, value: solved },
  { id: "lang_100h", name: "Полиглот", description: "100 часов языков", goal: 6000, value: (w) => totalOf(w, ITEM.korean) + totalOf(w, ITEM.english) },
  { id: "study_100h", name: "Архивариус", description: "100 часов учёбы", goal: 6000, value: (w) => totalOf(w, ITEM.studyMinutes) },
  { id: "focus_100h", name: "Архитектор", description: "100 часов работы над проектами", goal: 6000, value: (w) => totalOf(w, ITEM.focusMinutes) },
  { id: "income_1m", name: "Первый миллион", description: "Доход 1 000 000 KZT", goal: 1_000_000, value: (w) => incomeKzt(w) },
  { id: "run_100", name: "Быстрее тени", description: "100 километров бега", goal: 100, value: (w) => totalOf(w, ITEM.runKm) },
  { id: "sleep_30", name: "Хранитель рассвета", description: "30 раз лечь вовремя", goal: 30, value: earlyNights },
  { id: "boss_1", name: "Победитель босса", description: "Победить первого босса", goal: 1, value: beaten },
  { id: "boss_10", name: "Зачистка подземелья", description: "Победить 10 боссов", goal: 10, value: beaten },
  { id: "rank_s", name: "Охотник S-ранга", description: "Достичь ранга S", goal: 75, value: (w) => w.game.level },
];

export const titleProgress = (title: TitleDefinition, world: World) =>
  Math.min(1, Math.max(0, title.value(world) / title.goal));
