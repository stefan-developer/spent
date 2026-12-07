import { useEffect, useRef, type ReactNode } from 'react'
import { Check, X } from 'lucide-react'

// Open pages, topmost last. Pages can stack (category page → expense editor),
// so Escape closes only the top one and the body stays locked until the last closes.
const openPages: object[] = []

/**
 * Full-screen modal page (Fitness-style "Add Workout"): X to close top-left,
 * accent ✓ to save top-right, big title, content scrolls under the keyboard.
 */
export default function FullPage({
  open,
  title,
  onClose,
  onSave,
  saveDisabled,
  headerRight,
  floating,
  children,
}: {
  open: boolean
  title: ReactNode
  onClose: () => void
  onSave?: () => void
  saveDisabled?: boolean
  headerRight?: ReactNode
  floating?: ReactNode // floats bottom-right, where the tab bar's + sits
  children: ReactNode
}) {
  // latest onClose without re-running the effect below, which would reorder the stack
  const closeRef = useRef(onClose)
  useEffect(() => {
    closeRef.current = onClose
  })

  useEffect(() => {
    if (!open) return
    const self = {}
    openPages.push(self)
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && openPages[openPages.length - 1] === self) closeRef.current()
    }
    window.addEventListener('keydown', onKey)
    document.body.style.overflow = 'hidden'
    return () => {
      window.removeEventListener('keydown', onKey)
      openPages.splice(openPages.indexOf(self), 1)
      if (openPages.length === 0) document.body.style.overflow = ''
    }
  }, [open])

  if (!open) return null

  return (
    <div
      className="animate-rise fixed inset-0 z-50 overflow-y-auto"
      style={{ background: 'var(--bg)' }}
      role="dialog"
      aria-modal="true"
    >
      <div
        className={`mx-auto w-full max-w-md px-5 ${floating ? 'pb-28' : 'pb-16'}`}
        style={{ paddingTop: 'calc(env(safe-area-inset-top) + 14px)' }}
      >
        <div className="flex items-center justify-between">
          <button
            onClick={onClose}
            aria-label="Zatvori"
            className="press flex h-11 w-11 items-center justify-center rounded-full"
            style={{ background: 'color-mix(in srgb, var(--ink) 8%, transparent)' }}
          >
            <X size={21} />
          </button>
          <div className="flex items-center gap-2">
            {headerRight}
            {onSave && (
              <button
                onClick={onSave}
                disabled={saveDisabled}
                aria-label="Sačuvaj"
                className="press flex h-11 w-11 items-center justify-center rounded-full"
                style={{
                  background: saveDisabled
                    ? 'color-mix(in srgb, var(--accent) 22%, transparent)'
                    : 'var(--accent)',
                  color: saveDisabled ? 'var(--ink-3)' : 'var(--on-accent)',
                }}
              >
                <Check size={22} strokeWidth={2.8} />
              </button>
            )}
          </div>
        </div>
        <h1 className="mt-4 text-[28px] font-bold leading-tight">{title}</h1>
        {children}
      </div>
      {/* inside the dialog, so VoiceOver reaches it; a page stacked on top covers it */}
      {floating && (
        <div
          className="pointer-events-none fixed inset-x-0 z-10"
          style={{ bottom: 'var(--float-bottom)' }}
        >
          <div className="mx-auto flex w-full max-w-md justify-end px-4 *:pointer-events-auto">
            {floating}
          </div>
        </div>
      )}
    </div>
  )
}
