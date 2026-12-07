import { updateSettings, useSettings } from '../lib/settings'
import Segmented from './Segmented'

const OPTIONS = [
  { key: 'month', label: 'Mesec' },
  { key: 'salary', label: 'Plata' },
] as const

/** Mesec ↔ Plata: which window the app looks through. Shown once a payday is set. */
export default function PeriodToggle() {
  const { view } = useSettings()
  return (
    <Segmented
      label="Prikaz"
      options={OPTIONS}
      value={view === 'salary' ? 'salary' : 'month'}
      onChange={(key) => updateSettings({ view: key })}
    />
  )
}
