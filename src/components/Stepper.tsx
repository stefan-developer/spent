import { ChevronLeft, ChevronRight } from 'lucide-react'

/** ‹ › pair for stepping through periods; › dims at the furthest one allowed. */
export default function Stepper({
  onPrev,
  onNext,
  canNext,
  prevLabel,
  nextLabel,
}: {
  onPrev: () => void
  onNext: () => void
  canNext: boolean
  prevLabel: string
  nextLabel: string
}) {
  const bg = { background: 'color-mix(in srgb, var(--ink) 7%, transparent)' }
  return (
    <div className="flex items-center gap-2">
      <button
        className="press flex h-11 w-11 items-center justify-center rounded-full"
        style={bg}
        onClick={onPrev}
        aria-label={prevLabel}
      >
        <ChevronLeft size={22} strokeWidth={2.5} />
      </button>
      <button
        className="press flex h-11 w-11 items-center justify-center rounded-full"
        style={{ ...bg, opacity: canNext ? 1 : 0.35 }}
        disabled={!canNext}
        onClick={onNext}
        aria-label={nextLabel}
      >
        <ChevronRight size={22} strokeWidth={2.5} />
      </button>
    </div>
  )
}
