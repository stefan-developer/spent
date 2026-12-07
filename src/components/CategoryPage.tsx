import { useState } from 'react'
import { useLiveQuery } from 'dexie-react-hooks'
import { Leaf, Plus, TrendingDown, TrendingUp, TriangleAlert } from 'lucide-react'
import { catColor, db, type Category, type Expense } from '../db'
import {
  dayLabel,
  fmtDin,
  fmtNum,
  MONTHS_NOM,
  MONTHS_SHORT,
  todayStr,
  type Month,
} from '../lib/format'
import {
  addDays,
  clampToday,
  defaultDateFor,
  elapsedDays,
  rangeLabel,
  spanPhrase,
  spanPrevPhrase,
  spanRange,
  spanStep,
  switchSpan,
  usePeriodCfg,
  type Range,
  type Span,
} from '../lib/period'
import { expensesIn, newestFirst, totalOf } from '../lib/queries'
import CategoryIcon from './CategoryIcon'
import ExpenseRow from './ExpenseRow'
import FullPage from './FullPage'
import Meter from './Meter'
import Segmented from './Segmented'
import Stepper from './Stepper'
import TrendColumns, { type TrendPoint } from './TrendColumns'

const entries = (n: number) => `${n} ${n % 10 === 1 && n % 100 !== 11 ? 'unos' : 'unosa'}`

const WEEKDAYS = ['pon', 'uto', 'sre', 'čet', 'pet', 'sub', 'ned']

/** The spending spread across r: by day for a week or period, by month for a year. */
function columns(span: Span, r: Range, list: Expense[]): TrendPoint[] {
  const today = todayStr()
  if (span === 'year') {
    const totals = Array<number>(12).fill(0)
    for (const e of list) totals[Number(e.date.slice(5, 7)) - 1] += e.amount
    return totals.map((total, m) => ({
      label: MONTHS_SHORT[m],
      name: MONTHS_NOM[m],
      total,
      current: today.slice(0, 7) === `${r.start.slice(0, 4)}-${String(m + 1).padStart(2, '0')}`,
    }))
  }
  const byDay = new Map<string, number>()
  for (const e of list) byDay.set(e.date, (byDay.get(e.date) ?? 0) + e.amount)
  return Array.from({ length: r.days }, (_, i) => {
    const date = addDays(r.start, i)
    return {
      // a week names its days; a period marks every 7th date
      label: span === 'week' ? WEEKDAYS[i] : i % 7 === 0 ? `${Number(date.slice(8))}.` : '',
      name: dayLabel(date),
      total: byDay.get(date) ?? 0,
      current: date === today,
    }
  })
}

/** Months of r's year with tracking: from the very first entry (or January) to now (or December). */
function trackedMonths(r: Range, firstDate: string | undefined): number {
  if (!firstDate) return 0
  const year = Number(r.start.slice(0, 4))
  const now = new Date()
  const firstYear = Number(firstDate.slice(0, 4))
  const from = firstYear < year ? 0 : firstYear === year ? Number(firstDate.slice(5, 7)) - 1 : 12
  const to = year < now.getFullYear() ? 11 : year === now.getFullYear() ? now.getMonth() : -1
  return Math.max(0, to - from + 1)
}

/**
 * Drill-down from a category row: its expenses by week, period (month or salary) or
 * year, with total, change, spread and limit; + adds straight into it.
 */
export default function CategoryPage({
  category,
  initialMonth,
  onClose,
  onEdit,
  onAdd,
}: {
  category: Category
  initialMonth: Month
  onClose: () => void
  onEdit: (e: Expense) => void
  onAdd: (date: string) => void
}) {
  const cfg = usePeriodCfg()
  const [span, setSpan] = useState<Span>('month')
  // the day being looked at: today, or the near end of the stretch on screen
  const [at, setAt] = useState(() => defaultDateFor(initialMonth, cfg))
  const range = spanRange(span, at, cfg)
  const prevRange = spanStep(span, range, -1, cfg)

  const expenses = useLiveQuery(() => expensesIn(range), [range.start, range.end])
  const prevExpenses =
    useLiveQuery(() => expensesIn(prevRange), [prevRange.start, prevRange.end]) ?? []
  const lastDate = useLiveQuery(
    async () =>
      (
        await db.expenses
          .orderBy('date')
          .reverse()
          .filter((e) => e.categoryId === category.id)
          .first()
      )?.date,
    [category.id],
  )
  const firstDate = useLiveQuery(async () => (await db.expenses.orderBy('date').first())?.date, [])

  const loaded = expenses !== undefined
  const all = expenses ?? []
  const list = all.filter((e) => e.categoryId === category.id).sort(newestFirst)
  const total = totalOf(list)
  const prevTotal = totalOf(prevExpenses.filter((e) => e.categoryId === category.id))
  const allTotal = totalOf(all)
  const share = allTotal > 0 ? (total / allTotal) * 100 : 0

  const elapsed = elapsedDays(range)
  const diff = total - prevTotal
  const showDelta = elapsed > 0 && prevTotal > 0 && list.length > 0 && diff !== 0

  const months = span === 'year' ? trackedMonths(range, firstDate) : 0
  const perMonth = months >= 2 && total > 0 ? total / months : 0

  // forward: always one past now (to enter ahead), further only where this category has entries
  const ahead = spanStep(span, spanRange(span, todayStr(), cfg), 1, cfg).start
  const furthest = lastDate && lastDate > ahead ? lastDate : ahead
  const canNext = spanStep(span, range, 1, cfg).start <= furthest

  const step = (dir: -1 | 1) => setAt(clampToday(spanStep(span, range, dir, cfg)))
  const pickSpan = (to: Span) => {
    if (to === span) return
    setAt(switchSpan(to, range, at, cfg))
    setSpan(to)
  }

  const phrase = spanPhrase(span, range, cfg)
  // "ove nedelje" doesn't say which days; an older week's phrase already is its dates
  const caption =
    span === 'week' && phrase !== rangeLabel(range) ? `${phrase} · ${rangeLabel(range)}` : phrase
  const [prevLabel, nextLabel] = {
    week: ['Prethodna nedelja', 'Sledeća nedelja'],
    month: cfg.salary ? ['Prethodna plata', 'Sledeća plata'] : ['Prethodni mesec', 'Sledeći mesec'],
    year: ['Prethodna godina', 'Sledeća godina'],
  }[span]

  // a year lists its entries month by month (list is newest first)
  const byMonth: [number, Expense[]][] = []
  if (span === 'year') {
    for (const e of list) {
      const m = Number(e.date.slice(5, 7)) - 1
      const group = byMonth[byMonth.length - 1]
      if (group?.[0] === m) group[1].push(e)
      else byMonth.push([m, [e]])
    }
  }

  const budget = category.budget ?? 0
  const color = catColor(category.color)

  return (
    <FullPage
      open
      title={
        <span className="flex items-center gap-3">
          <span
            className="flex h-11 w-11 shrink-0 items-center justify-center rounded-2xl"
            style={{ background: `color-mix(in srgb, ${color} 16%, transparent)` }}
          >
            <CategoryIcon icon={category.icon} size={24} color={color} />
          </span>
          <span className="min-w-0 truncate">{category.name}</span>
        </span>
      }
      onClose={onClose}
      headerRight={
        <Stepper
          onPrev={() => step(-1)}
          onNext={() => step(1)}
          canNext={canNext}
          prevLabel={prevLabel}
          nextLabel={nextLabel}
        />
      }
      floating={
        <button
          onClick={() => onAdd(clampToday(range))}
          aria-label={`Dodaj trošak u ${category.name}`}
          className="lg lg-tint lg-swell flex h-[62px] w-[62px] items-center justify-center rounded-full"
        >
          <Plus size={28} strokeWidth={2.6} />
        </button>
      }
    >
      <div className="mt-4">
        <Segmented
          stretch
          label="Period"
          options={[
            { key: 'week', label: 'Nedelja' },
            { key: 'month', label: cfg.salary ? 'Plata' : 'Mesec' },
            { key: 'year', label: 'Godina' },
          ]}
          value={span}
          onChange={pickSpan}
        />
      </div>

      {/* the category's total for the stretch, and how it spread */}
      <section className="card mt-3 p-5">
        <div className="text-[13px]" style={{ color: 'var(--ink-2)' }}>
          Potrošeno {caption}
        </div>
        <div className="mt-1.5 flex items-baseline gap-1.5">
          <span className="text-[48px] font-bold leading-none tracking-tight">{fmtNum(total)}</span>
          <span className="text-xl font-semibold" style={{ color: 'var(--ink-2)' }}>
            din
          </span>
        </div>
        {showDelta && (
          <div
            className="mt-3 flex items-center gap-1.5 text-[13px] font-medium"
            style={{ color: diff < 0 ? 'var(--good)' : 'var(--danger)' }}
          >
            {diff < 0 ? <TrendingDown size={15} /> : <TrendingUp size={15} />}
            {fmtNum(Math.abs(diff))} din {diff < 0 ? 'manje' : 'više'} nego{' '}
            {spanPrevPhrase(span, range, cfg)}
          </div>
        )}
        {list.length > 0 && (
          <div className="mt-1 text-[13px]" style={{ color: 'var(--ink-2)' }}>
            {entries(list.length)} · {share < 1 ? '<1' : Math.round(share)}% ukupne potrošnje
          </div>
        )}
        {perMonth > 0 && (
          <div className="mt-1 text-[13px]" style={{ color: 'var(--ink-2)' }}>
            Prosečno {fmtDin(perMonth)} mesečno
          </div>
        )}
        {list.length > 0 && (
          <div className="mt-5">
            <TrendColumns
              key={span + range.start}
              data={columns(span, range, list)}
              hue={color}
              flat
            />
          </div>
        )}
      </section>

      {/* category limit — it's per month (or salary) */}
      {span === 'month' && budget > 0 && (
        <section className="card mt-3 p-4">
          <div className="flex items-center justify-between text-sm">
            <span className="font-medium">Mesečni limit</span>
            <span className="tnum" style={{ color: 'var(--ink-2)' }}>
              {fmtNum(total)} / {fmtNum(budget)} din
            </span>
          </div>
          <div className="mt-2">
            <Meter value={total} max={budget} hue={color} />
          </div>
          {total > budget && (
            <div
              className="mt-2 flex items-center gap-1.5 text-[13px] font-medium"
              style={{ color: 'var(--danger)' }}
            >
              <TriangleAlert size={14} />
              Preko limita za {fmtNum(total - budget)} din
            </div>
          )}
        </section>
      )}

      {/* nothing in this category in the stretch */}
      {loaded && list.length === 0 && (
        <section className="card mt-3 flex flex-col items-center px-5 py-12 text-center">
          <span
            className="flex h-14 w-14 items-center justify-center rounded-full"
            style={{ background: 'color-mix(in srgb, var(--accent) 12%, transparent)' }}
          >
            <Leaf size={26} style={{ color: 'var(--accent)' }} />
          </span>
          <p className="mt-3 text-sm font-medium">Nema troškova {phrase}</p>
          <p className="mt-1 text-xs" style={{ color: 'var(--ink-3)' }}>
            {elapsed === 0 ? 'Dodaj unapred pomoću + dugmeta' : 'Dodaj pomoću + dugmeta'}
          </p>
        </section>
      )}

      {/* the expenses, newest first — tap to edit */}
      {span !== 'year' && list.length > 0 && (
        <section className="card mt-3 px-5 py-4">
          <h2 className="text-base font-semibold">Troškovi</h2>
          <div className="mt-1">
            {list.map((e, i) => (
              <div key={e.id} className={i > 0 ? 'hairline-t' : ''}>
                <ExpenseRow
                  expense={e}
                  category={category}
                  showDay
                  noteAsTitle
                  onClick={() => onEdit(e)}
                />
              </div>
            ))}
          </div>
        </section>
      )}
      {byMonth.map(([m, items]) => (
        <div key={m} className="mt-4">
          <div className="flex items-baseline justify-between px-1">
            <span className="text-sm font-semibold">{MONTHS_NOM[m]}</span>
            <span className="tnum text-xs" style={{ color: 'var(--ink-3)' }}>
              {fmtDin(totalOf(items))}
            </span>
          </div>
          <div className="card mt-1.5 px-4 py-1">
            {items.map((e, i) => (
              <div key={e.id} className={i > 0 ? 'hairline-t' : ''}>
                <ExpenseRow
                  expense={e}
                  category={category}
                  showDay
                  noteAsTitle
                  onClick={() => onEdit(e)}
                />
              </div>
            ))}
          </div>
        </div>
      ))}
    </FullPage>
  )
}
