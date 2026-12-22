/** Шесть категорий ежедневных квестов и соответствующих им статов. */
export const CATEGORIES = [
  { id: "str", code: "STR", label: "Тренировка" },
  { id: "agi", code: "AGI", label: "Competitive Programming" },
  { id: "int", code: "INT", label: "Учёба" },
  { id: "lang", code: "LANG", label: "Языки" },
  { id: "wealth", code: "WEALTH", label: "Проекты и деньги" },
  { id: "vit", code: "VIT", label: "Сон" },
] as const;

export type CategoryId = (typeof CATEGORIES)[number]["id"];
export const CATEGORY_IDS = CATEGORIES.map((c) => c.id) as [CategoryId, ...CategoryId[]];
export const categoryById = (id: string) => CATEGORIES.find((c) => c.id === id)!;

/** Встроенные пункты: на них ссылаются интеграции и боссы. */
export const ITEM = {
  runKm: "run_km",
  gymMinutes: "gym_min",
  steps: "steps",
  solved: "cp_solved",
  studyMinutes: "study_min",
  studyTasks: "study_tasks",
  korean: "ko_min",
  english: "en_min",
  focusMinutes: "focus_min",
  bedtime: "vit_bed",
} as const;

/**
 * Единица пункта «лечь до…»: значение — минуты после полудня, чем меньше, тем
 * раньше. Полдень выбран началом, чтобы 23:30 было «раньше» 00:30.
 */
export const BEDTIME_UNIT = "bedtime";
const mod = (n: number, m: number) => ((n % m) + m) % m;
export const minutesAfterNoon = (minuteOfDay: number) => mod(minuteOfDay - 720, 1440);
export const minuteOfDayFromNoon = (afterNoon: number) => mod(afterNoon + 720, 1440);

/** Стартовые нормы: id, категория, название, единица, норма, включён. */
export const DEFAULT_ITEMS: readonly [string, CategoryId, string, string, number, boolean][] = [
  ["pushups", "str", "Отжимания", "раз", 30, true],
  ["squats", "str", "Приседания", "раз", 30, true],
  ["abs", "str", "Пресс", "раз", 30, true],
  ["pullups", "str", "Подтягивания", "раз", 5, false],
  [ITEM.runKm, "str", "Бег", "км", 2, false],
  [ITEM.gymMinutes, "str", "Зал", "мин", 45, false],
  [ITEM.steps, "str", "Шаги", "шагов", 8000, false],
  [ITEM.solved, "agi", "Задачи", "задач", 2, true],
  [ITEM.studyMinutes, "int", "Учёба", "мин", 60, true],
  [ITEM.studyTasks, "int", "Задания", "шт", 1, true],
  [ITEM.korean, "lang", "Корейский", "мин", 30, true],
  [ITEM.english, "lang", "Английский", "мин", 30, true],
  [ITEM.focusMinutes, "wealth", "Фокус", "мин", 60, true],
  // 750 минут после полудня = 00:30.
  [ITEM.bedtime, "vit", "Лечь до", BEDTIME_UNIT, 750, true],
];
