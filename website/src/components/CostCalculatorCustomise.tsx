'use client'
import { minutesToSlider, SETTINGS, type MachineID, type RunnerID } from '../lib/ci-cost'
import { osOf, type FormState } from '../lib/ci-cost-form'
import { int, num } from '../lib/ci-cost-format'

/** The collapsed Customise panel, loaded only when it is opened. */
export function CostCalculatorCustomise({
  form,
  onChange,
  stats,
}: {
  form: FormState
  onChange: (patch: Partial<FormState>) => void
  stats: string
}) {
  return (
    <div className="cc-grid">
      <fieldset>
        <legend>Hosted CI</legend>
        <label>
          Exact minutes per month
          <input
            type="text"
            inputMode="numeric"
            autoComplete="off"
            value={form.minutesText}
            onChange={(e) => {
              const value = e.target.value
              onChange({ minutesText: value, sliderPos: minutesToSlider(num(value)) })
            }}
            onBlur={(e) => {
              if (e.target.value.trim() !== '') onChange({ minutesText: int(num(e.target.value)) })
            }}
          />
        </label>
        <label>
          Runner size
          <select
            value={form.runner}
            onChange={(e) => {
              const id = e.target.value as RunnerID
              onChange({ runner: id, os: osOf(id) })
            }}
          >
            {(Object.keys(SETTINGS.runners) as RunnerID[]).map((id) => (
              <option key={id} value={id}>
                {`${SETTINGS.runners[id].label}: $${SETTINGS.runners[id].perMinute.toFixed(3)}/min`}
              </option>
            ))}
          </select>
        </label>
      </fieldset>

      <fieldset>
        <legend>Jobs</legend>
        <div className="cc-pair">
          <label>
            Average job (min)
            <input type="number" inputMode="decimal" min="0.1" step="0.5" value={form.duration} onChange={(e) => onChange({ duration: e.target.value })} />
          </label>
          <label>
            Busy hours a day
            <input type="number" inputMode="numeric" min="1" max="24" step="1" value={form.busyHours} onChange={(e) => onChange({ busyHours: e.target.value })} />
          </label>
          <label>
            Busy days a month
            <input type="number" inputMode="numeric" min="1" max="31" step="1" value={form.busyDays} onChange={(e) => onChange({ busyDays: e.target.value })} />
          </label>
          <label>
            % of jobs in busy hours
            <input type="number" inputMode="numeric" min="0" max="100" step="5" value={form.busyShare} onChange={(e) => onChange({ busyShare: e.target.value })} />
          </label>
          <label>
            Busiest hour ÷ average
            <input type="number" inputMode="decimal" min="1" step="0.25" value={form.peakFactor} onChange={(e) => onChange({ peakFactor: e.target.value })} />
          </label>
        </div>
      </fieldset>

      <fieldset>
        <legend>Queue</legend>
        <div className="cc-pair">
          <label>
            % of jobs that wait, max
            <input type="number" inputMode="numeric" min="0.1" max="100" step="1" value={form.maxWaitProb} onChange={(e) => onChange({ maxWaitProb: e.target.value })} />
          </label>
          <label>
            Mean wait, max (min)
            <input type="number" inputMode="decimal" min="0" step="0.5" value={form.maxMeanWait} onChange={(e) => onChange({ maxMeanWait: e.target.value })} />
          </label>
        </div>
        <p className="cc-stats">{stats}</p>
      </fieldset>

      <fieldset>
        <legend>Machines</legend>
        <label>
          Machine
          <select
            value={form.machine}
            onChange={(e) => {
              const id = e.target.value as MachineID
              const m = SETTINGS.machines[id]
              onChange({ machine: id, machineMonthly: String(m.monthly), runnersPerMachine: String(m.runners) })
            }}
          >
            {(Object.keys(SETTINGS.machines) as MachineID[]).map((id) => (
              <option key={id} value={id}>
                {SETTINGS.machines[id].label}
              </option>
            ))}
          </select>
        </label>
        <div className="cc-pair">
          <label>
            $ per machine a month
            <input type="number" inputMode="decimal" min="0" step="5" value={form.machineMonthly} onChange={(e) => onChange({ machineMonthly: e.target.value })} />
          </label>
          <label>
            Runners per machine
            <input type="number" inputMode="numeric" min="1" step="1" value={form.runnersPerMachine} onChange={(e) => onChange({ runnersPerMachine: e.target.value })} />
          </label>
        </div>
      </fieldset>
    </div>
  )
}
