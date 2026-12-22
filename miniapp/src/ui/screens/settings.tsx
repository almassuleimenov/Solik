"use client";

import { useState } from "react";
import { BEDTIME_UNIT, CATEGORIES, categoryById, minuteOfDayFromNoon, minutesAfterNoon, type CategoryId } from "@/domain/catalog";
import { formatAmount, formatNumber, parseNumber } from "@/domain/format";
import { CURRENCIES, rateToKzt } from "@/domain/settings";
import type { ItemRow } from "@/domain/world";
import type { SettingsPatch } from "@/server/actions";
import { Button, Chips, EditValue, Field, IconButton, NUMERIC, Row, same, ScreenBar, Section, Switch, TimeRow } from "../parts";
import { useUi } from "../store";
import { askToWrite, webApp } from "../telegram";
import { inCurrency } from "./history";
import { Avatar } from "./player";

export function SettingsScreen() {
  const { act, notify, openSheet, push, world } = useUi();
  const s = world.settings;
  const update = (patch: SettingsPatch) => act({ type: "updateSettings", patch });
  const rate = rateToKzt(s, s.currency);

  const editNumber = (title: string, label: string, initial: number, allowZero: boolean, save: (n: number) => SettingsPatch) =>
    openSheet(title, <EditValue numeric allowZero={allowZero} label={label} initial={formatPlain(initial)} onSave={(_, n) => update(save(n))} />);
  const goal = (kzt: number) => (kzt > 0 ? inCurrency(world, kzt) : "не задана");

  return (
    <>
      <ScreenBar title="Настройки" />
      <Section title="Игрок">
        <Row
          title="Имя"
          value={s.nickname}
          onClick={() => openSheet("Имя Игрока", (
            <EditValue label="Имя или ник" initial={s.nickname} max={40} onSave={async (v) => (v ? update({ nickname: v }) : { ok: false })} />
          ))}
        />
        <AvatarRow />
      </Section>

      <Section title="Квесты">
        {CATEGORIES.map((c) => (
          <Row
            key={c.id}
            title={c.label}
            subtitle={world.categories.find((r) => r.id === c.id)?.enabled ? undefined : "Выключена"}
            value={c.code}
            onClick={() => push({ name: "category", id: c.id })}
          />
        ))}
      </Section>

      <Section title="Время">
        <TimeRow
          title="Конец дня"
          subtitle="Сделанное до этого часа засчитывается вчерашнему дню"
          minutes={s.dayEndMinutes}
          onChange={(v) => {
            // Позже полудня «конец дня» съел бы следующий день.
            if (v > 720) notify("Конец дня должен быть до 12:00.");
            else void update({ dayEndMinutes: v });
          }}
        />
        <Row title="Часовой пояс" subtitle="Берётся с телефона" value={s.timezone} />
        <Row
          title="Дней отдыха в неделю"
          value={s.restDaysPerWeek}
          onClick={() => editNumber("Дней отдыха в неделю", "От 0 до 6", s.restDaysPerWeek, true, (n) => ({
            restDaysPerWeek: Math.min(6, Math.round(n)),
          }))}
        />
      </Section>

      <Section title="Уведомления">
        <Row
          title="Сообщения Системы"
          subtitle="Приходят от бота в Telegram"
          trailing={
            <Switch
              label="Сообщения Системы"
              checked={s.notificationsEnabled}
              onChange={async (on) => {
                if (on && !(await askToWrite())) notify("Нажми «Старт» в чате с ботом, иначе он не сможет писать.");
                void update({ notificationsEnabled: on });
              }}
            />
          }
        />
        {s.notificationsEnabled && (
          <>
            <TimeRow title="Утро: список квестов" minutes={s.morningMinutes} onChange={(v) => void update({ morningMinutes: v })} />
            <TimeRow title="Вечер: что не закрыто" minutes={s.eveningMinutes} onChange={(v) => void update({ eveningMinutes: v })} />
            <TimeRow title="Воскресенье: итоги недели" minutes={s.weeklyMinutes} onChange={(v) => void update({ weeklyMinutes: v })} />
            <p className="small" style={{ padding: "12px 0" }}>
              Ещё Система предупредит за час до конца дня и за 30 минут до отбоя. Время отбоя меняется в категории «Сон».
            </p>
          </>
        )}
        <Row
          title="Статус в чате"
          subtitle="Закреплённое сообщение: уровень, стрик и что осталось"
          trailing={<Switch label="Статус в чате" checked={s.statusMessage} onChange={(v) => void update({ statusMessage: v })} />}
        />
      </Section>

      <Section title="Автоматическая проверка">
        <CodeforcesRows />
        <HealthRows />
      </Section>

      <Section title="Деньги">
        <div className="stack g8">
          <p className="small">Валюта по умолчанию</p>
          <Chips label="Валюта по умолчанию" options={same(CURRENCIES)} selected={s.currency} onSelect={(currency) => void update({ currency })} />
        </div>
        <Row
          title="Цель на месяц" value={goal(s.monthIncomeGoalKzt)}
          onClick={() => editNumber("Цель на месяц", `Сумма, ${s.currency}`, s.monthIncomeGoalKzt / rate, true, (n) => ({ monthIncomeGoalKzt: n * rate }))}
        />
        <Row
          title="Цель на год" value={goal(s.yearIncomeGoalKzt)}
          onClick={() => editNumber("Цель на год", `Сумма, ${s.currency}`, s.yearIncomeGoalKzt / rate, true, (n) => ({ yearIncomeGoalKzt: n * rate }))}
        />
        <Row
          title="Курс USD" subtitle="Для новых записей" value={`${formatPlain(s.usdRate)} ₸`}
          onClick={() => editNumber("Курс USD", "Тенге за единицу", s.usdRate, false, (n) => ({ usdRate: n }))}
        />
        <Row
          title="Курс KRW" subtitle="Для новых записей" value={`${formatPlain(s.krwRate)} ₸`}
          onClick={() => editNumber("Курс KRW", "Тенге за единицу", s.krwRate, false, (n) => ({ krwRate: n }))}
        />
      </Section>

      <Section title="Данные">
        <Row title="Копии и сброс" subtitle="Экспорт, импорт, автоматические копии" onClick={() => push({ name: "backup" })} />
        {webApp()?.isVersionAtLeast("8.0") && (
          <Row title="Добавить на экран «Домой»" onClick={() => webApp()?.addToHomeScreen()} />
        )}
      </Section>
    </>
  );
}

/** Для поля ввода: без округления до десятых, с запятой. */
const formatPlain = (n: number) => String(Math.round(n * 1e6) / 1e6).replace(".", ",");

const AVATAR_SIZE = 384;
/** Обрезает до квадрата и сжимает: аватар лежит в базе и в копиях. */
async function toAvatar(file: File): Promise<string> {
  const image = await createImageBitmap(file);
  const side = Math.min(image.width, image.height);
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = Math.min(AVATAR_SIZE, side);
  canvas.getContext("2d")!.drawImage(
    image, (image.width - side) / 2, (image.height - side) / 2, side, side, 0, 0, canvas.width, canvas.height,
  );
  return canvas.toDataURL("image/jpeg", 0.8).split(",")[1]!;
}

function AvatarRow() {
  const { act, notify, world } = useUi();
  const save = (avatarBase64: string | null) => act({ type: "updateSettings", patch: { avatarBase64 } });
  return (
    <>
      <label className="row">
        <span className="row-main"><span>Аватар</span><Avatar size={40} /></span>
        <input
          type="file" accept="image/*" className="sr"
          onChange={async (e) => {
            const file = e.target.files?.[0];
            e.target.value = "";
            if (!file) return;
            try {
              await save(await toAvatar(file));
            } catch {
              notify("Этот файл не открылся как картинка. Выбери другой.");
            }
          }}
        />
      </label>
      {world.settings.avatarBase64 && <Row title="Убрать аватар" tone="c-muted" onClick={() => void save(null)} />}
    </>
  );
}

function CodeforcesRows() {
  const { act, openSheet, syncCodeforces, world } = useUi();
  const [busy, setBusy] = useState(false);
  const { cfHandle, cfRating, cfSyncedAt } = world.settings;
  const sync = async () => {
    setBusy(true);
    await syncCodeforces();
    setBusy(false);
  };
  return (
    <>
      <Row
        title="Хэндл Codeforces"
        subtitle={cfRating === null ? undefined : `Рейтинг ${cfRating}`}
        value={cfHandle || "не указан"}
        onClick={() => openSheet("Codeforces", (
          <EditValue
            label="Хэндл" initial={cfHandle} max={40}
            onSave={async (handle) => {
              const saved = await act({ type: "updateSettings", patch: { cfHandle: handle } });
              if (saved.ok && handle && handle !== cfHandle) void sync();
              return saved;
            }}
          />
        ))}
      />
      {cfHandle && (
        <Row
          title={busy ? "Проверяю решения…" : "Проверить сейчас"}
          subtitle={cfSyncedAt
            ? `Последний раз в ${new Date(cfSyncedAt).toLocaleTimeString("ru-RU", { hour: "2-digit", minute: "2-digit" })}`
            : "Ещё не синхронизировано"}
          onClick={busy ? undefined : () => void sync()}
        />
      )}
    </>
  );
}

function HealthRows() {
  const { act, openSheet, world } = useUi();
  const { healthEnabled } = world.settings;
  const create = async () => {
    const created = await act({ type: "createHealthToken" });
    if (created.ok) openSheet("Ключ для «Команд»", <HealthKey token={created.result as string} />);
  };
  return (
    <>
      <Row
        title="Apple Health"
        subtitle="Шаги, бег, тренировки и сон через приложение «Команды»"
        trailing={
          <Switch
            label="Apple Health" checked={healthEnabled}
            onChange={(on) => void (on ? create() : act({ type: "updateSettings", patch: { healthEnabled: false } }))}
          />
        }
      />
      {healthEnabled && <Row title="Новый ключ" subtitle="Старый перестанет работать" onClick={() => void create()} />}
    </>
  );
}

function HealthKey({ token }: { token: string }) {
  const { notify } = useUi();
  const copy = (text: string) =>
    navigator.clipboard.writeText(text).then(() => notify("Скопировано"), () => notify("Не скопировалось. Выдели текст вручную."));
  const url = `${location.origin}/api/health`;
  return (
    <div className="stack g16">
      <p className="small">Ключ показывается один раз. Как собрать команду на iPhone, описано в miniapp/docs/SETUP.md.</p>
      <div className="stack g8"><p className="data pre">{url}</p><Button kind="quiet" onClick={() => copy(url)}>Скопировать адрес</Button></div>
      <div className="stack g8"><p className="data pre">Bearer {token}</p><Button onClick={() => copy(`Bearer ${token}`)}>Скопировать ключ</Button></div>
    </div>
  );
}

/** Нормы, вес XP и справочники одной категории. */
export function CategoryScreen({ id }: { id: CategoryId }) {
  const { act, openSheet, world } = useUi();
  const row = world.categories.find((c) => c.id === id)!;
  const items = world.items.filter((i) => i.categoryId === id && !i.archived);
  const update = (change: { enabled?: boolean; anyItem?: boolean; xpWeight?: number }) => act({ type: "updateCategory", id, ...change });
  return (
    <>
      <ScreenBar title={categoryById(id).label} />
      <p className="small">Изменения действуют с сегодняшнего дня. Прошлые дни остаются со своими нормами.</p>
      <Row title="Категория включена" trailing={<Switch label="Категория включена" checked={row.enabled} onChange={(v) => void update({ enabled: v })} />} />
      <Row
        title="Вес XP" subtitle="1 — обычный, 2 — вдвое больше опыта" value={formatNumber(row.xpWeight)}
        onClick={() => openSheet("Вес XP", (
          <EditValue numeric label="От 0,1 до 5" initial={formatPlain(row.xpWeight)} onSave={(_, n) => update({ xpWeight: Math.min(5, Math.max(0.1, n)) })} />
        ))}
      />
      {items.length > 1 && (
        <Row
          title="Достаточно одного пункта" subtitle="Иначе для квеста нужны все"
          trailing={<Switch label="Достаточно одного пункта" checked={row.anyItem} onChange={(v) => void update({ anyItem: v })} />}
        />
      )}
      <Section title="Нормы">
        {items.map((item) => <NormRow key={item.id} item={item} />)}
        {id === "str" && (
          <div style={{ marginTop: 12 }}>
            <Button kind="quiet" onClick={() => openSheet("Новое упражнение", <NewItemForm />)}>Добавить упражнение</Button>
          </div>
        )}
      </Section>
      {id === "int" && <Catalog table="subjects" title="Предметы" addLabel="Добавить предмет" />}
      {id === "wealth" && <Catalog table="projects" title="Проекты" addLabel="Добавить проект" />}
    </>
  );
}

function NormRow({ item }: { item: ItemRow }) {
  const { act, notify, openSheet } = useUi();
  const update = (change: { target?: number; enabled?: boolean; archived?: boolean }) => act({ type: "updateItem", id: item.id, ...change });
  if (item.unit === BEDTIME_UNIT) {
    return (
      <TimeRow
        title="Лечь до"
        minutes={minuteOfDayFromNoon(item.target)}
        onChange={(m) => {
          // Цель «лечь в 14:00» ломает сравнение времени.
          if (m >= 600 && m < 1080) notify("Время сна: между 18:00 и 10:00.");
          else void update({ target: minutesAfterNoon(m) });
        }}
      />
    );
  }
  return (
    <Row
      title={item.name}
      tone={item.enabled ? "" : "c-muted"}
      subtitle={`${formatAmount(item.target, item.unit)} в день`}
      onClick={() => openSheet(item.name, (
        <EditValue numeric label={`Норма, ${item.unit}`} initial={formatPlain(item.target)} onSave={(_, n) => update({ target: n })} />
      ))}
      trailing={
        <>
          {item.id.startsWith("custom_") && (
            <IconButton name="close" label={`Убрать упражнение: ${item.name}`} onClick={() => void update({ archived: true })} />
          )}
          <Switch label={`${item.name}: включено`} checked={item.enabled} onChange={(v) => void update({ enabled: v })} />
        </>
      }
    />
  );
}

function NewItemForm() {
  const { act, closeSheet } = useUi();
  const [name, setName] = useState("");
  const [target, setTarget] = useState("");
  const [unit, setUnit] = useState<"раз" | "мин" | "км">("раз");
  const [errors, setErrors] = useState<{ name?: string; target?: string }>({});
  const save = async () => {
    const value = parseNumber(target);
    const bad = value === null || value <= 0;
    setErrors({ name: name.trim() ? undefined : "Назови упражнение", target: bad ? "Введи число больше нуля" : undefined });
    if (bad || !name.trim()) return;
    if ((await act({ type: "addItem", name, unit, target: value })).ok) closeSheet();
  };
  return (
    <form className="stack g16" onSubmit={(e) => { e.preventDefault(); void save(); }}>
      <Field autoFocus label="Название" value={name} maxLength={60} error={errors.name} onChange={(e) => setName(e.target.value)} />
      <Field label="Норма в день" value={target} error={errors.target} {...NUMERIC} onChange={(e) => setTarget(e.target.value)} />
      <Chips label="Единица" options={same(["раз", "мин", "км"] as const)} selected={unit} onSelect={setUnit} />
      <Button onClick={save}>Добавить упражнение</Button>
    </form>
  );
}

function Catalog({ table, title, addLabel }: { table: "subjects" | "projects"; title: string; addLabel: string }) {
  const { act, openSheet, world } = useUi();
  const rows = world[table].filter((r) => !r.archived);
  return (
    <Section title={title}>
      {!rows.length && <p className="small">Пока пусто. Добавленное можно выбирать при записи.</p>}
      {rows.map((r) => (
        <Row
          key={r.id} title={r.name}
          trailing={<IconButton name="close" label={`Убрать: ${r.name}`} onClick={() => void act({ type: "archiveCatalog", table, id: r.id })} />}
        />
      ))}
      <div style={{ marginTop: 12 }}>
        <Button
          kind="quiet"
          onClick={() => openSheet(addLabel, (
            <EditValue label="Название" initial="" onSave={async (name) => (name ? act({ type: "addCatalog", table, name }) : { ok: false })} />
          ))}
        >
          {addLabel}
        </Button>
      </div>
    </Section>
  );
}
