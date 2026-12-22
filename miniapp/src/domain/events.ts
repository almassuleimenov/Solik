/** Событие, о котором Система сообщает немедленно. */
export type SystemEvent =
  | { type: "level"; level: number }
  | { type: "rank"; rank: string }
  | { type: "title"; name: string; description: string }
  | { type: "boss"; title: string; rewardXp: number }
  /** lostXp больше нуля, если провален и штраф. */
  | { type: "failed"; lostXp: number; penaltyIgnored: boolean; misses: number };

/** Текст Системы: один и тот же в окне и в сообщении бота. */
export function describeEvent(event: SystemEvent): { title: string; body: string } {
  switch (event.type) {
    case "level":
      return { title: "Уровень повышен", body: `Игрок достиг уровня ${event.level}` };
    case "rank":
      return { title: `Новый ранг: ${event.rank}`, body: `Игрок признан охотником ранга ${event.rank}` };
    case "title":
      return { title: `Получен титул «${event.name}»`, body: event.description };
    case "boss":
      return { title: "Босс повержен", body: `«${event.title}». Награда: ${event.rewardXp} XP` };
    case "failed": {
      const parts: string[] = [];
      if (event.lostXp > 0) parts.push(`Списано ${event.lostXp} XP.`);
      if (event.misses >= 2) {
        parts.push(`Пропущено дней подряд: ${event.misses}. Главное правило нарушено, штраф будет расти.`);
      } else if (event.misses === 1) {
        parts.push("Стрик сброшен. Не пропускай второй день подряд.");
      }
      if (event.misses > 0) parts.push("На сегодня назначен штрафной квест.");
      return {
        title: event.penaltyIgnored ? "Штраф не выполнен" : "Ежедневный квест провален",
        body: parts.join(" "),
      };
    }
  }
}
