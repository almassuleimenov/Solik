/// Шесть категорий ежедневных квестов и соответствующих им статов.
enum QuestCategory {
  strength('str', 'STR', 'Тренировка'),
  agility('agi', 'AGI', 'Competitive Programming'),
  intellect('int', 'INT', 'Учёба'),
  languages('lang', 'LANG', 'Языки'),
  wealth('wealth', 'WEALTH', 'Проекты и деньги'),
  vitality('vit', 'VIT', 'Сон');

  const QuestCategory(this.id, this.code, this.label);

  final String id;
  final String code;
  final String label;

  static QuestCategory byId(String id) =>
      values.firstWhere((category) => category.id == id);
}

/// Идентификаторы встроенных пунктов: на них ссылаются интеграции и боссы.
abstract final class ItemIds {
  static const runKm = 'run_km';
  static const gymMinutes = 'gym_min';
  static const steps = 'steps';
  static const solved = 'cp_solved';
  static const studyMinutes = 'study_min';
  static const studyTasks = 'study_tasks';
  static const korean = 'ko_min';
  static const english = 'en_min';
  static const focusMinutes = 'focus_min';
  static const bedtime = 'vit_bed';
}

/// Единица пункта «лечь до…»: значение — минуты после полудня, чем меньше,
/// тем раньше. Полдень выбран началом, чтобы 23:30 было «раньше» 00:30.
const bedtimeUnit = 'bedtime';

int minutesAfterNoon(int minuteOfDay) => (minuteOfDay - 12 * 60) % (24 * 60);

int minuteOfDayFromNoon(int afterNoon) => (afterNoon + 12 * 60) % (24 * 60);
