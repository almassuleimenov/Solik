"use client";

import { useCallback, useEffect, useState } from "react";
import type { BackupInfo } from "@/server/actions";
import { Button, Row, ScreenBar, Section } from "../parts";
import { useUi } from "../store";

const when = (iso: string) =>
  new Date(iso).toLocaleString("ru-RU", { day: "numeric", month: "long", hour: "2-digit", minute: "2-digit" });

export function BackupScreen() {
  const { act, ask, notify, openSheet, closeSheet } = useUi();
  const [list, setList] = useState<BackupInfo[] | null>(null);
  const refresh = useCallback(async () => {
    const answer = await act({ type: "listBackups" });
    if (answer.ok) setList(answer.result as BackupInfo[]);
  }, [act]);
  useEffect(() => {
    // Ответ приходит позже: это загрузка, а не пересчёт состояния.
    // eslint-disable-next-line react-hooks/set-state-in-effect
    void refresh();
  }, [refresh]);

  const send = async (id?: number) => {
    if ((await act({ type: "sendBackup", id })).ok) notify("Копия отправлена в чат с ботом.");
  };
  const confirmReplace = (source: string) =>
    ask({
      title: "Заменить все данные?",
      body: `${source} заменит всё, что есть сейчас. Перед этим текущие данные сохранятся отдельной копией.`,
      confirm: "Заменить данные",
      cancel: "Отмена",
      tone: "penalty",
    });
  const importFile = async (file: File) => {
    // Сервер принимает запросы до 4,5 МБ.
    if (file.size > 4_000_000) return notify("Файл больше 4 МБ. Это не похоже на копию «Системы».");
    const data = await file.text();
    if (!(await confirmReplace(`Файл «${file.name}»`))) return;
    if ((await act({ type: "importBackup", data })).ok) {
      notify("Данные восстановлены.");
      await refresh();
    }
  };
  const restore = async (backup: BackupInfo) => {
    closeSheet();
    if (!(await confirmReplace(`Копия от ${when(backup.createdAt)}`))) return;
    if ((await act({ type: "restoreBackup", id: backup.id })).ok) {
      notify("Данные восстановлены.");
      await refresh();
    }
  };
  const reset = async () => {
    const first = await ask({
      title: "Сбросить прогресс?",
      body: "Исчезнут записи, уровень, титулы, боссы, доходы и рефлексии. Настройки, нормы и справочники останутся.",
      confirm: "Продолжить",
      cancel: "Отмена",
      tone: "penalty",
    });
    if (!first) return;
    const second = await ask({
      title: "Точно начать с нуля?",
      body: "Система сохранит копию перед сбросом. Вернуть прогресс можно будет только из неё.",
      confirm: "Сбросить прогресс",
      cancel: "Оставить всё как есть",
      tone: "penalty",
    });
    if (second && (await act({ type: "resetProgress" })).ok) {
      notify("Прогресс сброшен. Копия сохранена.");
      await refresh();
    }
  };

  return (
    <>
      <ScreenBar title="Копии и сброс" />
      <div className="stack g12">
        <p className="small">В копии все записи, доходы и заметки. Файл не зашифрован: не пересылай его посторонним.</p>
        <Button onClick={() => send()}>Прислать копию в чат</Button>
        <label className="row">
          <span className="row-main"><span>Восстановить из файла<span className="small" style={{ display: "block" }}>Подходят и копии из версии для iPhone</span></span></span>
          <input
            type="file" accept=".json,application/json" className="sr"
            onChange={(e) => {
              const file = e.target.files?.[0];
              e.target.value = "";
              if (file) void importFile(file);
            }}
          />
        </label>
      </div>
      <Section title="Автоматические копии">
        <p className="small">Раз в неделю бот присылает копию в чат. Здесь хранятся четыре последних и те, что сделаны перед заменой или сбросом.</p>
        {list?.length === 0 && <p style={{ padding: "12px 0" }}>Пока нет ни одной.</p>}
        {list?.map((b) => (
          <Row
            key={b.id} title={b.label} subtitle={when(b.createdAt)}
            onClick={() => openSheet(b.label, (
              <div className="stack g8">
                <p className="small" style={{ marginBottom: 8 }}>{when(b.createdAt)}</p>
                <Button onClick={async () => { await send(b.id); closeSheet(); }}>Прислать в чат</Button>
                <Button kind="danger" onClick={() => restore(b)}>Восстановить</Button>
              </div>
            ))}
          />
        ))}
      </Section>
      <Section title="Сброс"><Button kind="danger" onClick={reset}>Сбросить прогресс</Button></Section>
    </>
  );
}
