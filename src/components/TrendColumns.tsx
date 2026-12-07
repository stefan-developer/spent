import { useState } from 'react'
import { fmtCompact, fmtDin, fmtNum } from '../lib/format'

export interface TrendPoint {
  label: string // under the column; '' leaves it unlabelled
  name: string // in the tap tooltip
  total: number
  current: boolean
}

const niceCeil = (v: number) => {
  if (v <= 0) return 1000
  const p = Math.pow(10, Math.floor(Math.log10(v)))
  const n = v / p
  const m = n <= 1 ? 1 : n <= 2 ? 2 : n <= 2.5 ? 2.5 : n <= 5 ? 5 : 10
  return m * p
}

const PLOT_H = 150
const GUTTER = 30 // room for the tick labels: "1,25k"

/** Axis ticks are halves of round numbers, so keep the second decimal: 1.250 → "1,25k". */
const fmtTick = (n: number) =>
  n >= 1000 ? `${String(Math.round(n / 10) / 100).replace('.', ',')}k` : fmtNum(n)

/**
 * Columns over time. By default the current one is in the full hue and the rest in a
 * lighter step of it (now vs. before); `flat` paints them all in the hue, for spreads
 * where no column is the point (a category's days or months). Up to ~31 columns.
 */
export default function TrendColumns({
  data,
  hue = 'var(--accent)',
  flat = false,
}: {
  data: TrendPoint[]
  hue?: string
  flat?: boolean
}) {
  const [picked, setPicked] = useState<number | null>(null)
  const selected = picked != null && picked < data.length ? picked : null
  const max = niceCeil(Math.max(...data.map((d) => d.total)))
  const ticks = [max, max / 2]
  const dense = data.length > 12
  const radius = dense ? 2 : 4

  return (
    <div>
      <div className="relative" style={{ height: PLOT_H }}>
        {/* grid: solid hairlines, recessive */}
        {ticks.map((t) => (
          <div
            key={t}
            className="pointer-events-none absolute inset-x-0"
            style={{ bottom: `${(t / max) * 100}%` }}
          >
            <div style={{ borderTop: '1px solid var(--grid)' }} />
            <span
              className="tnum absolute right-0 top-0 z-10 -translate-y-1/2 pl-1 text-[10px]"
              style={{ color: 'var(--ink-3)', background: 'var(--surface)' }}
            >
              {fmtTick(t)}
            </span>
          </div>
        ))}
        <div
          className="pointer-events-none absolute inset-x-0 bottom-0"
          style={{ borderTop: '1px solid color-mix(in srgb, var(--ink) 14%, transparent)' }}
        />

        {/* columns — clear of the tick labels on the right */}
        <div className="absolute inset-y-0 left-0 flex items-end" style={{ right: GUTTER }}>
          {data.map((d, i) => {
            const h = Math.max(d.total > 0 ? 3 : 0, (d.total / max) * PLOT_H)
            const isSel = selected === i
            return (
              <button
                key={i}
                className="relative flex h-full min-w-0 flex-1 flex-col items-center justify-end"
                onClick={() => setPicked(isSel ? null : i)}
                aria-label={`${d.name}: ${fmtDin(d.total)}`}
              >
                {d.current && d.total > 0 && !dense && (
                  <span
                    className="mb-1 whitespace-nowrap text-[10px] font-semibold"
                    style={{ color: 'var(--ink-2)' }}
                  >
                    {fmtCompact(d.total)}
                  </span>
                )}
                <span
                  className="transition-all duration-500"
                  style={{
                    width: 'min(22px, 64%)',
                    height: h,
                    borderRadius: `${radius}px ${radius}px 0 0`,
                    background:
                      flat || d.current ? hue : `color-mix(in srgb, ${hue} 32%, transparent)`,
                    // a picked column stands out: brighter, or the others step back
                    filter: isSel && !flat ? 'brightness(1.25)' : undefined,
                    opacity: flat && selected != null && !isSel ? 0.4 : 1,
                  }}
                />
              </button>
            )
          })}

          {/* tap tooltip — leans inward near the edges so it stays inside the card */}
          {selected != null && (
            <div
              className="glass-strong animate-pop-in pointer-events-none absolute top-0 z-10 whitespace-nowrap rounded-full px-3 py-1.5 text-xs font-medium"
              style={{
                left: `${((selected + 0.5) / data.length) * 100}%`,
                // `translate`, not `transform`: the pop-in animation owns transform
                translate: `-${((selected + 0.5) / data.length) * 100}% 0`,
              }}
            >
              {data[selected].name} —{' '}
              <span className="font-semibold">{fmtDin(data[selected].total)}</span>
            </div>
          )}
        </div>
      </div>

      {/* labels, centred under their columns (they may overhang a narrow one) */}
      <div className="relative mt-1.5 h-3" style={{ marginRight: GUTTER }}>
        {data.map((d, i) =>
          d.label ? (
            <span
              key={i}
              className="absolute top-0 -translate-x-1/2 whitespace-nowrap text-[10px] font-medium leading-3"
              style={{
                left: `${((i + 0.5) / data.length) * 100}%`,
                color: d.current ? 'var(--ink-2)' : 'var(--ink-3)',
              }}
            >
              {d.label}
            </span>
          ) : null,
        )}
      </div>
    </div>
  )
}
