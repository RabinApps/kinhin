'use client'
import { lazy, Suspense, useEffect, useRef, useState } from 'react'
import { int, mins, num, pct, plural, usd } from '../lib/ci-cost-format'
import type { CalculatorResult, FormState } from '../lib/ci-cost-form'
import type { Os, RunnerID } from '../lib/ci-cost'
import type { FitResult, HostOS } from '../lib/ci-cost-machines'

// The CI cost calculator (/calculator): the GitHub-hosted bill against a
// self-hosted fleet sized with Erlang C and checked against Kinhin's host
// capacity rules. Everything runs in the browser; no input leaves the page.
// The maths, prices, machines and defaults live in src/lib/ci-cost.ts and
// src/lib/ci-cost-machines.ts (tested by their *.test.ts files). The first
// paint uses the server's result; the maths and the collapsed Customise panel
// load in their own chunks on first interaction, so they add nothing to the
// first load.

const Customise = lazy(() => import('./CostCalculatorCustomise').then((m) => ({ default: m.CostCalculatorCustomise })))

type FormModule = typeof import('../lib/ci-cost-form')
let formModule: FormModule | null = null
let formModulePromise: Promise<FormModule> | null = null
function loadFormModule(): Promise<FormModule> {
  if (!formModulePromise) {
    formModulePromise = import('../lib/ci-cost-form').then((m) => {
      formModule = m
      return m
    })
  }
  return formModulePromise
}

const OS_LABELS: Record<Os, string> = { linux: 'Linux', windows: 'Windows', macos: 'macOS' }

function fitOverValue(fit: FitResult, hostOs: HostOS): string {
  const parts: string[] = []
  if (fit.overCpu > 0) parts.push(`${int(fit.overCpu)} vCPU`)
  if (fit.overRamGb > 0) parts.push(`${int(fit.overRamGb)} GB RAM`)
  if (parts.length > 0) return `Over by ${parts.join(' and ')}`
  if (fit.macosVms > fit.macosVmCap) return `Max ${fit.macosVmCap} macOS VMs`
  if (fit.dockerSlots > fit.dockerSlotCap) return `Max ${fit.dockerSlotCap} Docker slots`
  if (fit.incompatible.length > 0) return hostOs === 'linux' ? 'Linux host: Docker only' : 'Not supported on this host'
  return 'Does not fit'
}

function fitProblemLine(fit: FitResult): string {
  if (fit.overCpu > 0 || fit.overRamGb > 0) return 'Reduce a runner size, the runner count, or pick a bigger machine under Customise.'
  if (fit.macosVms > fit.macosVmCap) return `Apple allows ${fit.macosVmCap} macOS Tart VMs per Mac. Lower the VM count under Customise.`
  if (fit.dockerSlots > fit.dockerSlotCap) return `Docker allows ${fit.dockerSlotCap} slots per machine (docker.max_slots). Lower the count under Customise.`
  if (fit.incompatible.length > 0) return 'Tart VMs and Apple containers need a Mac host. Linux hosts run Docker only. Fix the setup under Customise.'
  return 'Fix the runner setup under Customise.'
}

interface Props {
  initialForm: FormState
  initialResult: CalculatorResult
  osRunners: Record<Os, RunnerID>
  sliderSteps: number
  ticks: { label: string; at: number }[]
}

export function CostCalculator({ initialForm, initialResult, osRunners, sliderSteps, ticks }: Props) {
  const [form, setForm] = useState<FormState>(initialForm)
  const [result, setResult] = useState<CalculatorResult>(initialResult)
  const [dirty, setDirty] = useState(false)
  const [customiseRequested, setCustomiseRequested] = useState(false)

  const apply = (patch: Partial<FormState>) => {
    setForm((f) => ({ ...f, ...patch }))
    setDirty(true)
  }
  const preload = () => {
    if (!formModule) void loadFormModule()
  }

  useEffect(() => {
    if (!dirty) return
    let cancelled = false
    void loadFormModule().then((m) => {
      if (!cancelled) setResult(m.scenarioFromForm(form))
    })
    return () => {
      cancelled = true
    }
  }, [form, dirty])

  const s = result
  const minutes = num(form.minutesText)
  const duration = num(form.duration)

  const invalid = !s.sizing
  const available = !invalid && s.plan.available
  const over = !invalid && s.plan.reason === 'not-fit'
  const hostedOnly = !invalid && (s.plan.reason === 'windows' || s.plan.reason === 'no-runners')
  const neutral = invalid || over || hostedOnly || (available && s.plan.savings < 0)
  const savings = available ? s.plan.savings : 0
  const target = available ? Math.abs(savings) : 0
  const [shown, setShown] = useState(target)
  const shownRef = useRef(target)
  const frameRef = useRef(0)
  const firstPaint = useRef(true)

  // Count the savings to their new value, but not on first paint.
  useEffect(() => {
    cancelAnimationFrame(frameRef.current)
    if (firstPaint.current) {
      firstPaint.current = false
      shownRef.current = target
      setShown(target)
      return
    }
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) {
      shownRef.current = target
      setShown(target)
      return
    }
    const from = shownRef.current
    const start = performance.now()
    const step = (now: number) => {
      const t = Math.min(1, (now - start) / 350)
      const v = from + (target - from) * (1 - (1 - t) ** 3)
      shownRef.current = v
      setShown(v)
      if (t < 1) frameRef.current = requestAnimationFrame(step)
    }
    frameRef.current = requestAnimationFrame(step)
    return () => cancelAnimationFrame(frameRef.current)
  }, [target])

  const machineWord = form.hostOs === 'macos' ? 'Mac mini' : 'Linux mini PC'
  const machineWords = form.hostOs === 'macos' ? 'Mac minis' : 'Linux mini PCs'
  const selfMonthly = available ? s.plan.monthly : 0
  const selfName = available ? `${plural(s.plan.machines, machineWord, machineWords)} of your own` : 'Your own machines'
  const hostedName = `GitHub-hosted ${OS_LABELS[form.os]}`
  const blacksmithName = `Blacksmith ${OS_LABELS[form.os]}`

  const heroLabel = invalid ? 'You save' : over ? 'Setup does not fit' : hostedOnly ? 'Cheapest hosted bill' : savings < 0 ? 'Hosted is cheaper by' : 'You save'
  const heroLine = invalid
    ? s.invalid
      ? 'Check Customise: job length, busy days and hours, and both queue targets must be above 0.'
      : 'More than 100,000 runners: check Customise.'
    : over
      ? fitProblemLine(s.fit)
      : hostedOnly
        ? s.plan.reason === 'windows'
          ? 'Windows needs hosted runners. Kinhin runs macOS and Linux CI only.'
          : form.os === 'macos'
            ? 'This setup has no macOS runners. Under Customise, set Setup preset to macOS only.'
            : 'This setup has no Linux runners. Under Customise, set Setup preset to Linux containers.'
        : savings >= 0
          ? `${usd(savings * 12)} a year${s.bestHosted > 0 ? `, ${pct(savings / s.bestHosted)} off your CI bill` : ''}.`
          : 'at these inputs.'

  const top = available ? Math.max(s.hosted, s.blacksmith, selfMonthly) : invalid ? 0 : Math.max(s.hosted, s.blacksmith)
  const hostedShare = invalid ? (s.hosted > 0 ? 1 : 0) : top > 0 ? s.hosted / top : 0
  const blacksmithShare = invalid ? (s.blacksmith > 0 ? 1 : 0) : top > 0 ? s.blacksmith / top : 0
  const selfShare = available && top > 0 ? selfMonthly / top : 0

  const months = s.financeMonths
  const hostPlural = form.hostOs === 'macos' ? 'Mac minis' : 'Linux mini PCs'
  const runnerPhrase = available && s.plan.runnersPerMachine > 0 ? `, with ${plural(s.plan.runnersPerMachine, 'runner', 'runners')} per machine` : ''
  const assume = `Assumes ${duration}-minute jobs, short queues, and ${hostPlural} at ${usd(s.hostMonthly)}/month over ${plural(months, 'month', 'months')} (0% APR)${runnerPhrase}. Change any of it under Customise.`

  const stats = s.sizing
    ? `${plural(s.sizing.runners, 'runner', 'runners')}: ${pct(s.sizing.waitProb)} of jobs wait, ${mins(s.sizing.meanWait)} on average, runners ${pct(s.sizing.utilisation)} busy at the peak.`
    : ''

  const onSlider = (pos: number) => {
    const commit = (m: FormModule) => apply({ sliderPos: pos, minutesText: int(m.sliderToMinutes(pos)) })
    if (formModule) commit(formModule)
    else void loadFormModule().then(commit)
  }

  const onOsChange = (os: Os) => {
    apply({ os, runner: osRunners[os] })
    const adapt = (m: FormModule) => {
      const setupPatch = m.setupForJobOs(os, form)
      if (Object.keys(setupPatch).length > 0) apply({ ...setupPatch, os, runner: osRunners[os] })
    }
    if (formModule) adapt(formModule)
    else void loadFormModule().then(adapt)
  }

  return (
    <form
      className="cc"
      aria-label="CI cost calculator"
      onSubmit={(e) => e.preventDefault()}
      onPointerDown={preload}
      onFocus={preload}
    >
      <div className="cc-controls">
        <div className="cc-slider">
          <div className="cc-slider-head">
            <label htmlFor="cc-minutes-slider">CI minutes per month</label>
            <output htmlFor="cc-minutes-slider">{int(minutes)}</output>
          </div>
          <input
            id="cc-minutes-slider"
            type="range"
            min={0}
            max={sliderSteps}
            step={1}
            value={form.sliderPos}
            aria-valuetext={`${int(minutes)} minutes`}
            onChange={(e) => onSlider(Number(e.target.value))}
          />
          <div className="cc-ticks" aria-hidden="true">
            {ticks.map((t) => (
              <span key={t.label} style={{ left: `${t.at}%` }}>
                {t.label}
              </span>
            ))}
          </div>
        </div>

        <fieldset className="cc-os">
          <legend>Your jobs run on</legend>
          <div className="cc-segments">
            {(Object.keys(OS_LABELS) as Os[]).map((os) => (
              <label key={os} className={form.os === os ? 'on' : ''}>
                <input
                  type="radio"
                  name="os"
                  value={os}
                  checked={form.os === os}
                  onChange={() => onOsChange(os)}
                />
                <span>{OS_LABELS[os]}</span>
              </label>
            ))}
          </div>
        </fieldset>
      </div>

      <section className={`cc-hero${neutral ? ' cc-neutral' : ''}${over ? ' cc-fit-error' : ''}`} aria-live="polite">
        <p className="cc-hero-label">{heroLabel}</p>
        <p className="cc-hero-value">
          {over ? (
            <output>{fitOverValue(s.fit, form.hostOs)}</output>
          ) : (
            <>
              <output>{usd(invalid ? 0 : hostedOnly ? s.bestHosted : shown)}</output>
              <span className="cc-unit">/month</span>
            </>
          )}
        </p>
        <p className="cc-hero-line">{heroLine}</p>
        <div className="cc-bars">
          <div className="cc-bar-row">
            <span className="cc-bar-name">{hostedName}</span>
            <span className="cc-bar-value">{`${usd(s.hosted)}/mo`}</span>
            <span className="cc-bar-track" aria-hidden="true">
              <span className="cc-bar cc-bar-hosted" style={{ width: `${Math.max(0, Math.min(1, hostedShare)) * 100}%` }} />
            </span>
          </div>
          <div className="cc-bar-row">
            <span className="cc-bar-name">{blacksmithName}</span>
            <span className="cc-bar-value">{`${usd(s.blacksmith)}/mo`}</span>
            <span className="cc-bar-track" aria-hidden="true">
              <span className="cc-bar cc-bar-blacksmith" style={{ width: `${Math.max(0, Math.min(1, blacksmithShare)) * 100}%` }} />
            </span>
          </div>
          <div className="cc-bar-row">
            <span className="cc-bar-name">{selfName}</span>
            <span className="cc-bar-value">{s.sizing && available ? `${usd(selfMonthly)}/mo` : '–'}</span>
            <span className="cc-bar-track" aria-hidden="true">
              <span className="cc-bar cc-bar-self" style={{ width: `${Math.max(0, Math.min(1, selfShare)) * 100}%` }} />
            </span>
          </div>
        </div>
      </section>

      <p className="cc-assume">{assume}</p>

      <details
        className="cc-custom"
        onToggle={(e) => {
          if (e.currentTarget.open) setCustomiseRequested(true)
        }}
      >
        <summary>Customise</summary>
        {customiseRequested && (
          <Suspense fallback={<p className="cc-fine">Loading…</p>}>
            <Customise form={form} stats={stats} fit={s.fit} onChange={apply} />
          </Suspense>
        )}
      </details>
    </form>
  )
}
