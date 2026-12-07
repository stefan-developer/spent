import { useLiveQuery } from 'dexie-react-hooks'
import { db } from '../db'
import { addMonths, monthIdx, type Month } from '../lib/format'
import { currentPeriod, periodOf, usePeriodCfg } from '../lib/period'
import Stepper from './Stepper'

export default function MonthSwitcher({
  month,
  onMonth,
}: {
  month: Month
  onMonth: (m: Month) => void
}) {
  const cfg = usePeriodCfg()
  // forward: always one period past now (to enter ahead), further only where entries exist
  const lastDate = useLiveQuery(async () => (await db.expenses.orderBy('date').last())?.date, [])
  const ahead = monthIdx(addMonths(currentPeriod(cfg), 1))
  const furthest = lastDate ? Math.max(ahead, monthIdx(periodOf(lastDate, cfg))) : ahead
  return (
    <Stepper
      onPrev={() => onMonth(addMonths(month, -1))}
      onNext={() => onMonth(addMonths(month, 1))}
      canNext={monthIdx(month) < furthest}
      prevLabel="Prethodni mesec"
      nextLabel="Sledeći mesec"
    />
  )
}
