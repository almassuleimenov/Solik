"use client";

import { useState } from "react";
import { formatDayShort, formatMoney, formatMonth, parseNumber } from "@/domain/format";
import { CURRENCIES, rateToKzt } from "@/domain/settings";
import { makeDay, monthFirst, monthKey, monthLast, yearOf } from "@/domain/time";
import { incomeKzt, type IncomeRow } from "@/domain/world";
import { Button, Chips, DateRow, Field, Gauge, IconButton, NUMERIC, Row, same, ScreenBar, Section } from "../parts";
import { useUi, useWorld } from "../store";
import { haptic } from "../telegram";
import { inCurrency } from "./history";

export function IncomeScreen() {
  const { act, notify, openSheet, world } = useUi();
  const month = monthKey(world.today);
  const year = yearOf(world.today);
  const remove = async (income: IncomeRow) => {
    if (!(await act({ type: "deleteIncome", id: income.id })).ok) return;
    notify("Доход удалён", { label: "Вернуть", run: () => void act({ type: "restoreIncome", income }) });
  };
  return (
    <>
      <ScreenBar title="Доход" />
      <div className="stack g24">
        <Goal title={formatMonth(month)} value={incomeKzt(world, monthFirst(month), monthLast(month))} goal={world.settings.monthIncomeGoalKzt} />
        <Goal title={`${year} год`} value={incomeKzt(world, makeDay(year, 1, 1), makeDay(year, 12, 31))} goal={world.settings.yearIncomeGoalKzt} />
        <Button onClick={() => openSheet("Новый доход", <IncomeForm />)}>Записать доход</Button>
      </div>
      {world.incomes.length > 0 && (
        <Section title="Записи">
          {world.incomes.map((income) => {
            const sum = formatMoney(income.amountMinor / 100, income.currency);
            return (
              <Row
                key={income.id}
                title={sum}
                subtitle={[formatDayShort(income.date), income.client, income.note].filter(Boolean).join(", ")}
                trailing={<IconButton name="close" label={`Удалить доход: ${sum}`} onClick={() => void remove(income)} />}
              />
            );
          })}
        </Section>
      )}
    </>
  );
}

function Goal({ title, value, goal }: { title: string; value: number; goal: number }) {
  const world = useWorld();
  return (
    <div className="stack g4">
      <p className="small">{title}</p>
      <p className="title">{inCurrency(world, value)}</p>
      {goal > 0 ? (
        <>
          <Gauge ratio={value / goal} height={20} label={`Цель: ${title}`} />
          <p className="data c-muted">Цель {inCurrency(world, goal)}</p>
        </>
      ) : (
        <p className="small">Цель задаётся в настройках</p>
      )}
    </div>
  );
}

function IncomeForm() {
  const { act, closeSheet, world } = useUi();
  const [text, setText] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [currency, setCurrency] = useState(world.settings.currency);
  const [client, setClient] = useState("");
  const [note, setNote] = useState("");
  const [day, setDay] = useState(world.today);
  const save = async () => {
    const amount = parseNumber(text);
    if (amount === null || amount <= 0) return setError("Введи сумму больше нуля");
    if (!(await act({ type: "addIncome", day, amount, currency, client, note })).ok) return;
    haptic("done");
    closeSheet();
  };
  return (
    <form className="stack g16" onSubmit={(e) => { e.preventDefault(); void save(); }}>
      <Field big autoFocus label="Сумма" value={text} error={error} {...NUMERIC} onChange={(e) => { setText(e.target.value); setError(null); }} />
      <Chips label="Валюта" options={same(CURRENCIES)} selected={currency} onSelect={setCurrency} />
      {currency !== "KZT" && <p className="small">Курс {rateToKzt(world.settings, currency)} ₸. Меняется в настройках.</p>}
      <Field label="Клиент или источник" value={client} maxLength={120} onChange={(e) => setClient(e.target.value)} />
      <Field label="Заметка" value={note} maxLength={300} onChange={(e) => setNote(e.target.value)} />
      <DateRow title="Дата" day={day} max={world.today} onChange={setDay} />
      <Button onClick={save}>Записать доход</Button>
    </form>
  );
}
