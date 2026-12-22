import type { Action } from "@/server/actions";
import type { State } from "@/server/store";

/**
 * Показывает итог действия до ответа сервера. Здесь только частые и
 * безопасные действия; остальные ждут ответа. Сервер всегда присылает полный
 * срез, поэтому расхождение живёт не дольше одного запроса.
 */
export function applyOptimistic(state: State, action: Action, tempId: number): State {
  const s = state.snapshot;
  const patch = (change: Partial<typeof s>): State => ({ ...state, snapshot: { ...s, ...change } });
  switch (action.type) {
    case "addEntry": {
      const item = s.items.find((i) => i.id === action.itemId);
      if (!item) return state;
      const { day, itemId, amount, activity, subjectId, projectId } = action;
      return patch({
        entries: [
          ...s.entries,
          {
            id: tempId, date: day, itemId, categoryId: item.categoryId, amount, source: "manual",
            createdAt: new Date().toISOString(), activity, subjectId, projectId,
          },
        ],
      });
    }
    case "deleteEntry":
      return patch({ entries: s.entries.filter((e) => e.id !== action.id) });
    case "deleteIncome":
      return patch({ incomes: s.incomes.filter((i) => i.id !== action.id) });
    case "setNote":
      return patch({ days: s.days.map((d) => (d.date === action.day ? { ...d, note: action.note } : d)) });
    case "updateSettings":
      return patch({ settings: { ...s.settings, ...action.patch } });
    case "updateItem":
      return patch({
        items: s.items.map((i) =>
          i.id === action.id
            ? {
                ...i,
                target: action.target ?? i.target,
                enabled: action.enabled ?? i.enabled,
                archived: action.archived ?? i.archived,
              }
            : i,
        ),
      });
    case "updateCategory":
      return patch({
        categories: s.categories.map((c) =>
          c.id === action.id ? { ...c, enabled: action.enabled ?? c.enabled, anyItem: action.anyItem ?? c.anyItem } : c,
        ),
      });
    case "ackEvents":
      return { ...state, events: state.events.filter((e) => !action.ids.includes(e.id)) };
    default:
      return state;
  }
}
