'use client'
import { lazy, Suspense, useEffect, useRef, useState } from 'react'
import { int, mins, num, pct, plural, usd } from '../lib/ci-cost-format'
import type { FormState } from '../lib/ci-cost-form'
import type { Os, RunnerID, ScenarioResult } from '../lib/ci-cost'

// The CI cost calculator (/calculator): the GitHub-hosted bill against a
// self-hosted fleet sized with Erlang C. Everything runs in the browser; no
// input leaves the page. The maths, prices, machines and defaults live in
// src/lib/ci-cost.ts (tested by ci-cost.test.ts). The first paint uses the
// server's result; the maths and the collapsed Customise panel load in their
// own chunks on first interaction, so they add nothing to the first load.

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

interface Props {
  initialForm: FormState
  initialResult: ScenarioResult
  osRunners: Record<Os, RunnerID>
  sliderSteps: number
  ticks: { label: string; at: number }[]
}

export function CostCalculator({ initialForm, initialResult, osRunners, sliderSteps, ticks }: Props) {
  const [form, setForm] = useState<FormState>(initialForm)
  const [result, setResult] = useState<ScenarioResult>(initialResult)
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
  const machineMonthly = num(form.machineMonthly)
  const runnersPerMachine = num(form.runnersPerMachine)

  const target = s.sizing ? Math.abs(s.savings ?? 0) : 0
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

  const isMac = form.machine === 'macmini'
  const machineWord = isMac ? 'Mac mini' : 'Linux computer'
  const hostedName = `GitHub-hosted ${OS_LABELS[form.os]}`
  const blacksmithName = `Blacksmith ${OS_LABELS[form.os]}`
  const selfName = s.sizing ? `${plural(s.machines ?? 0, machineWord, `${machineWord}s`)} of your own` : 'Your own machines'
  const assume = `Assumes ${duration}-minute jobs, short queues, and ${isMac ? 'Mac minis' : 'Linux computers'} at ${usd(machineMonthly)}/month financed with ${runnersPerMachine} runners each. Change any of it under Customise.`

  const top = s.sizing ? Math.max(s.hosted, s.blacksmith, s.selfHosted ?? 0) : 0
  const hostedShare = s.sizing ? (top > 0 ? s.hosted / top : 0) : s.hosted > 0 ? 1 : 0
  const blacksmithShare = s.sizing ? (top > 0 ? s.blacksmith / top : 0) : s.blacksmith > 0 ? 1 : 0
  const selfShare = s.sizing && top > 0 ? (s.selfHosted ?? 0) / top : 0
  const neutral = !s.sizing || (s.savings ?? 0) < 0
  const savings = s.savings ?? 0
  const savingsLabel = s.sizing && savings < 0 ? 'Hosted is cheaper by' : 'You save'
  const savingsLine = !s.sizing
    ? s.invalid
      ? 'Check Customise: job length, busy days and hours, and both queue targets must be above 0.'
      : 'More than 100,000 runners: check Customise.'
    : savings >= 0
      ? `${usd(savings * 12)} a year${s.bestHosted > 0 ? `, ${pct(savings / s.bestHosted)} off your CI bill` : ''}.`
      : 'at these inputs.'
  const stats = s.sizing
    ? `${plural(s.sizing.runners, 'runner', 'runners')}: ${pct(s.sizing.waitProb)} of jobs wait, ${mins(s.sizing.meanWait)} on average, runners ${pct(s.sizing.utilisation)} busy at the peak.`
    : ''

  const onSlider = (pos: number) => {
    const commit = (m: FormModule) => apply({ sliderPos: pos, minutesText: int(m.sliderToMinutes(pos)) })
    if (formModule) commit(formModule)
    else void loadFormModule().then(commit)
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
                  onChange={() => apply({ os, runner: osRunners[os] })}
                />
                <span>{OS_LABELS[os]}</span>
              </label>
            ))}
          </div>
        </fieldset>
      </div>

      <section className={`cc-hero${neutral ? ' cc-neutral' : ''}`} aria-live="polite">
        <p className="cc-hero-label">{savingsLabel}</p>
        <p className="cc-hero-value">
          <output>{usd(shown)}</output>
          <span className="cc-unit">/month</span>
        </p>
        <p className="cc-hero-line">{savingsLine}</p>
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
            <span className="cc-bar-value">{s.sizing ? `${usd(s.selfHosted ?? 0)}/mo` : '–'}</span>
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
            <Customise form={form} stats={stats} onChange={apply} />
          </Suspense>
        )}
      </details>
    </form>
  )
}
