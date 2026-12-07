/**
 * iOS-style segmented control: equal segments, the selection slides between them.
 * Sized to its widest label, or `stretch`ed across the row.
 */
export default function Segmented<T extends string>({
  options,
  value,
  onChange,
  label,
  stretch = false,
}: {
  options: readonly { key: T; label: string }[]
  value: T
  onChange: (key: T) => void
  label: string
  stretch?: boolean
}) {
  const n = options.length
  const at = Math.max(0, options.findIndex((o) => o.key === value))
  return (
    <div
      role="radiogroup"
      aria-label={label}
      className={`relative grid rounded-full p-1 ${stretch ? 'w-full' : 'w-max'}`}
      style={{
        gridTemplateColumns: `repeat(${n}, minmax(0, 1fr))`,
        background: 'color-mix(in srgb, var(--ink) 7%, transparent)',
      }}
    >
      <span
        aria-hidden
        className="absolute inset-y-1 rounded-full transition-[left] duration-[400ms] ease-[var(--spring)] motion-reduce:transition-none"
        style={{
          left: `calc(4px + (100% - 8px) * ${at / n})`,
          width: `calc((100% - 8px) / ${n})`,
          background: 'color-mix(in srgb, var(--ink) 13%, transparent)',
          boxShadow: 'inset 0 1px 0 rgba(255, 255, 255, 0.12)',
        }}
      />
      {options.map(({ key, label: text }) => {
        const on = key === value
        return (
          <button
            key={key}
            role="radio"
            aria-checked={on}
            onClick={() => onChange(key)}
            className={`press relative rounded-full px-4 text-[13px] font-semibold ${stretch ? 'py-2' : 'py-1.5'}`}
            style={{ color: on ? 'var(--ink)' : 'var(--ink-3)', transition: 'color 0.2s ease' }}
          >
            {text}
          </button>
        )
      })}
    </div>
  )
}
