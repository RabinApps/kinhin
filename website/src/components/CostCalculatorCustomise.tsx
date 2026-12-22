'use client'
import { minutesToSlider, SETTINGS, type RunnerID } from '../lib/ci-cost'
import {
  financeMonthly,
  financeMonths,
  HOST_PRESETS,
  hostPreset,
  MACHINE_SETTINGS,
  RUNTIMES,
  RUNTIME_ORDER,
  SETUP_PRESETS,
  type FitResult,
  type HostOS,
  type HostPresetID,
  type RuntimeID,
  type SetupPresetID,
} from '../lib/ci-cost-machines'
import { hostOsPatch, hostPresetPatch, osOf, setupForJobOs, setupPresetPatch, type FormState, type RunnerForm } from '../lib/ci-cost-form'
import { dateLabel, int, num, plural, usd } from '../lib/ci-cost-format'

function runtimeHint(runtime: RuntimeID, hostOs: HostOS): string {
  if (runtime !== 'docker') return RUNTIMES[runtime].hint
  return hostOs === 'macos'
    ? 'Linux containers. On a Mac, set isolation: shared. Up to 8 slots.'
    : 'Linux containers on this host. Up to 8 slots (docker.max_slots).'
}

function clampInt(value: string, min: number, max?: number): string {
  let v = Math.max(min, Math.floor(num(value)))
  if (max !== undefined) v = Math.min(max, v)
  return String(v)
}

function roomLabel(runtime: RuntimeID, room: number, fit: FitResult, form: FormState): string {
  if (!RUNTIMES[runtime].hosts.includes(form.hostOs)) {
    return form.hostOs === 'linux' ? 'Not supported on a Linux host.' : 'Not supported on this host.'
  }
  if (runtime === 'tart-macos' && fit.macosVms >= fit.macosVmCap) return `At the ${fit.macosVmCap}-VM macOS limit.`
  if (runtime === 'docker' && fit.dockerSlots >= fit.dockerSlotCap) return `At the ${fit.dockerSlotCap}-slot Docker limit.`
  if (room <= 0) return 'No room at this size.'
  if (runtime === 'tart-macos') {
    const rpv = Math.min(MACHINE_SETTINGS.runnersPerVmMax, Math.max(1, Math.floor(num(form.runners[runtime].runnersPerVm))))
    return `Room for ${int(room)} more ${room === 1 ? 'VM' : 'VMs'} (${plural(room * rpv, 'runner', 'runners')}).`
  }
  const unit = runtime === 'tart-linux' ? ['VM', 'VMs'] : runtime === 'appleContainer' ? ['container', 'containers'] : ['Docker slot', 'Docker slots']
  return `Room for ${int(room)} more ${room === 1 ? unit[0] : unit[1]}.`
}

function fitStatus(fit: FitResult): string {
  const uses = `Uses ${int(fit.usedCpu)} of ${int(fit.usableCpu)} vCPU and ${int(fit.usedRamGb)} of ${int(fit.usableRamGb)} GB RAM.`
  const problems: string[] = []
  if (fit.overCpu > 0 || fit.overRamGb > 0) {
    const parts: string[] = []
    if (fit.overCpu > 0) parts.push(`${int(fit.overCpu)} vCPU`)
    if (fit.overRamGb > 0) parts.push(`${int(fit.overRamGb)} GB RAM`)
    problems.push(`over by ${parts.join(' and ')}`)
  }
  if (fit.macosVms > fit.macosVmCap) problems.push(`macOS allows ${fit.macosVmCap} Tart VMs (you have ${fit.macosVms})`)
  if (fit.dockerSlots > fit.dockerSlotCap) problems.push(`Docker allows ${fit.dockerSlotCap} slots (you have ${fit.dockerSlots})`)
  if (fit.incompatible.length > 0) {
    const names = fit.incompatible.map((id) => RUNTIMES[id].label).join(', ')
    problems.push(`${names} ${fit.incompatible.length === 1 ? 'needs' : 'need'} a Mac host`)
  }
  return problems.length > 0 ? `Does not fit: ${problems.join('; ')}. ${uses}` : `Fits. ${uses}`
}

function runnerStatus(fit: FitResult): string {
  const mac = fit.runners.macos > 0 ? plural(fit.runners.macos, 'macOS runner', 'macOS runners') : 'no macOS runners'
  const lin = fit.runners.linux > 0 ? plural(fit.runners.linux, 'Linux runner', 'Linux runners') : 'no Linux runners'
  return `${fit.valid ? 'Per machine' : 'Configured'}: ${mac}, ${lin}.`
}

/** The collapsed Customise panel, loaded only when it is opened. */
export function CostCalculatorCustomise({
  form,
  onChange,
  stats,
  fit,
}: {
  form: FormState
  onChange: (patch: Partial<FormState>) => void
  stats: string
  fit: FitResult
}) {
  const setHost = (patch: Partial<FormState>) => onChange({ ...patch, hostPreset: 'custom', setupPreset: 'custom' })
  const setReserve = (patch: Partial<FormState>) => onChange({ ...patch, setupPreset: 'custom' })
  const patchRunner = (runtime: RuntimeID, key: keyof RunnerForm, value: string) => {
    onChange({
      setupPreset: 'custom',
      runners: { ...form.runners, [runtime]: { ...form.runners[runtime], [key]: value } },
    })
  }
  const blurRunner = (runtime: RuntimeID, key: keyof RunnerForm, value: string) => {
    const def = RUNTIMES[runtime]
    const next =
      key === 'count'
        ? clampInt(value, 0)
        : key === 'vcpu'
          ? clampInt(value, 1)
          : key === 'ramGb'
            ? clampInt(value, def.minRamGb)
            : clampInt(value, 1, MACHINE_SETTINGS.runnersPerVmMax)
    if (next !== form.runners[runtime][key]) patchRunner(runtime, key, next)
  }

  const host = form.hostPreset === 'custom' ? null : hostPreset(form.hostPreset)
  const source = host ? MACHINE_SETTINGS.sources[host.source] : null
  const months = financeMonths(num(form.financeMonths))
  const monthly = financeMonthly(num(form.upfront), months)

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
              const os = osOf(id)
              onChange({ ...setupForJobOs(os, form), runner: id, os })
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
        <legend>Machine</legend>
        <label>
          Machine preset
          <select
            value={form.hostPreset}
            onChange={(e) => onChange(hostPresetPatch(e.target.value as HostPresetID | 'custom', form))}
          >
            <option value="custom">Custom machine</option>
            <optgroup label="Mac mini">
              {HOST_PRESETS.filter((preset) => preset.os === 'macos').map((preset) => (
                <option key={preset.id} value={preset.id}>
                  {preset.label}
                </option>
              ))}
            </optgroup>
            <optgroup label="Linux mini PC">
              {HOST_PRESETS.filter((preset) => preset.os === 'linux').map((preset) => (
                <option key={preset.id} value={preset.id}>
                  {preset.label}
                </option>
              ))}
            </optgroup>
          </select>
        </label>
        <div className="cc-pair">
          <label>
            Host OS
            <select value={form.hostOs} onChange={(e) => onChange(hostOsPatch(e.target.value as HostOS, form))}>
              <option value="macos">macOS</option>
              <option value="linux">Linux</option>
            </select>
          </label>
          <label>
            Upfront price ($)
            <input
              type="number"
              inputMode="decimal"
              min="0"
              step="1"
              value={form.upfront}
              onChange={(e) => setHost({ upfront: e.target.value })}
              onBlur={(e) => {
                const next = String(Math.max(0, num(e.target.value)))
                if (next !== form.upfront) setHost({ upfront: next })
              }}
            />
          </label>
        </div>
        <div className="cc-triple">
          <label>
            CPU cores
            <input
              type="number"
              inputMode="numeric"
              min="1"
              step="1"
              value={form.hostCpu}
              onChange={(e) => setHost({ hostCpu: e.target.value })}
              onBlur={(e) => {
                const next = clampInt(e.target.value, 1)
                if (next !== form.hostCpu) setHost({ hostCpu: next })
              }}
            />
          </label>
          <label>
            RAM (GB)
            <input
              type="number"
              inputMode="numeric"
              min="1"
              step="1"
              value={form.hostRamGb}
              onChange={(e) => setHost({ hostRamGb: e.target.value })}
              onBlur={(e) => {
                const next = clampInt(e.target.value, 1)
                if (next !== form.hostRamGb) setHost({ hostRamGb: next })
              }}
            />
          </label>
          <label>
            SSD (GB)
            <input
              type="number"
              inputMode="numeric"
              min="1"
              step="1"
              value={form.hostStorageGb}
              onChange={(e) => setHost({ hostStorageGb: e.target.value })}
              onBlur={(e) => {
                const next = clampInt(e.target.value, 1)
                if (next !== form.hostStorageGb) setHost({ hostStorageGb: next })
              }}
            />
          </label>
        </div>
        <div className="cc-triple">
          <label>
            Finance term (months)
            <input
              type="number"
              inputMode="numeric"
              min="1"
              step="1"
              value={form.financeMonths}
              onChange={(e) => onChange({ financeMonths: e.target.value })}
              onBlur={(e) => {
                const next = clampInt(e.target.value, 1)
                if (next !== form.financeMonths) onChange({ financeMonths: next })
              }}
            />
          </label>
          <label>
            Reserved CPU
            <input
              type="number"
              inputMode="numeric"
              min="0"
              step="1"
              value={form.reserveCpu}
              onChange={(e) => setReserve({ reserveCpu: e.target.value })}
              onBlur={(e) => {
                const next = clampInt(e.target.value, 0)
                if (next !== form.reserveCpu) setReserve({ reserveCpu: next })
              }}
            />
          </label>
          <label>
            Reserved RAM (GB)
            <input
              type="number"
              inputMode="numeric"
              min="0"
              step="1"
              value={form.reserveRamGb}
              onChange={(e) => setReserve({ reserveRamGb: e.target.value })}
              onBlur={(e) => {
                const next = clampInt(e.target.value, 0)
                if (next !== form.reserveRamGb) setReserve({ reserveRamGb: next })
              }}
            />
          </label>
        </div>
        <p className="cc-note">
          {`Reserved CPU and RAM stay free for the host. Runners can use ${int(fit.usableCpu)} vCPU and ${int(fit.usableRamGb)} GB of RAM.`}
        </p>
        <p className="cc-note">
          {`${usd(num(form.upfront))} upfront, about ${usd(monthly)} a month over ${plural(months, 'month', 'months')} at 0% APR.`}
        </p>
        <p className="cc-note">
          {host && source ? (
            <>
              {`${host.note} Source: `}
              <a href={source.url}>{source.label}</a>
              {`, checked ${dateLabel(MACHINE_SETTINGS.hostPricesChecked)}.`}
            </>
          ) : (
            'Custom machine: edit the specs and price to match your quote.'
          )}
        </p>
      </fieldset>

      <fieldset className="cc-wide">
        <legend>Runner setup</legend>
        <label>
          Setup preset (also sets machine and job OS)
          <select
            value={form.setupPreset}
            onChange={(e) => onChange(setupPresetPatch(e.target.value as SetupPresetID | 'custom', form.os))}
          >
            <option value="custom">Custom setup</option>
            {SETUP_PRESETS.map((preset) => (
              <option key={preset.id} value={preset.id}>
                {preset.label}
              </option>
            ))}
          </select>
        </label>

        <div className="cc-runners">
          {RUNTIME_ORDER.map((runtime) => {
            const def = RUNTIMES[runtime]
            const row = form.runners[runtime]
            const room = fit.room[runtime]
            const roomText = roomLabel(runtime, room, fit, form)
            return (
              <div key={runtime} className="cc-run-row" role="group" aria-label={def.label}>
                <div className="cc-run-head">
                  <strong>{def.label}</strong>
                  <span className="cc-run-hint">{runtimeHint(runtime, form.hostOs)}</span>
                </div>
                <div className="cc-run-fields">
                  <label>
                    Count
                    <input
                      type="number"
                      inputMode="numeric"
                      min="0"
                      step="1"
                      aria-label={`${def.label} count`}
                      value={row.count}
                      onChange={(e) => patchRunner(runtime, 'count', e.target.value)}
                      onBlur={(e) => blurRunner(runtime, 'count', e.target.value)}
                    />
                  </label>
                  <label>
                    vCPU each
                    <input
                      type="number"
                      inputMode="numeric"
                      min="1"
                      step="1"
                      aria-label={`${def.label} vCPU each`}
                      value={row.vcpu}
                      onChange={(e) => patchRunner(runtime, 'vcpu', e.target.value)}
                      onBlur={(e) => blurRunner(runtime, 'vcpu', e.target.value)}
                    />
                  </label>
                  <label>
                    RAM each (GB)
                    <input
                      type="number"
                      inputMode="numeric"
                      min={def.minRamGb}
                      step="1"
                      aria-label={`${def.label} RAM each (GB)`}
                      value={row.ramGb}
                      onChange={(e) => patchRunner(runtime, 'ramGb', e.target.value)}
                      onBlur={(e) => blurRunner(runtime, 'ramGb', e.target.value)}
                    />
                  </label>
                  {runtime === 'tart-macos' && (
                    <label>
                      Runners / VM
                      <input
                        type="number"
                        inputMode="numeric"
                        min="1"
                        max={MACHINE_SETTINGS.runnersPerVmMax}
                        step="1"
                        aria-label={`${def.label} runners per VM`}
                        value={row.runnersPerVm}
                        onChange={(e) => patchRunner(runtime, 'runnersPerVm', e.target.value)}
                        onBlur={(e) => blurRunner(runtime, 'runnersPerVm', e.target.value)}
                      />
                    </label>
                  )}
                </div>
                <p className={`cc-room${room <= 0 ? ' cc-room-none' : ''}`}>{roomText}</p>
              </div>
            )
          })}
        </div>

        <div className={`cc-fit ${fit.valid ? 'cc-fit-ok' : 'cc-fit-bad'}`} role="status">
          <p className="cc-fit-status">{fitStatus(fit)}</p>
          <p className="cc-stats">{runnerStatus(fit)}</p>
        </div>
        <p className="cc-note">
          Disk is not checked: plan free space for the prepared image (~40–60 GB) plus each VM (~50 GB) or container slot (~8 GB).{' '}
          <a href="/guide/hardware">Hardware sizing</a>.
        </p>
      </fieldset>
    </div>
  )
}
