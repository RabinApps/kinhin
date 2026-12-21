// The maths behind the CI cost calculator (/calculator). Pure functions, no DOM,
// so src/lib/ci-cost.test.ts can check them under node --test.

/**
 * One place for every price, machine and default. Each value is an assumption
 * to confirm: change it here and the page and its tests follow.
 */
export const SETTINGS = {
  // Assumption to confirm: this is the right page to cite for GitHub's list prices.
  pricesSource: 'https://docs.github.com/en/billing/reference/actions-runner-pricing',
  // Assumption to confirm: the date the GitHub prices below were checked.
  pricesChecked: '2026-12-15',
  // Assumption to confirm: Blacksmith's list prices, checked on the date below.
  blacksmith: {
    source: 'https://www.blacksmith.sh/pricing',
    checked: '2026-12-21',
    // Assumption to confirm: 3,000 free x64 2-vCPU minutes a month per organization, not deducted here.
    freeMinutes: 3000,
    // Assumption to confirm: Blacksmith list prices in USD per minute for the closest runner size.
    perMinute: {
      // Assumption to confirm: Ubuntu x64 2 vCPU, $0.004 per minute.
      'linux-2': 0.004,
      // Assumption to confirm: Ubuntu x64 4 vCPU, $0.008 per minute.
      'linux-4': 0.008,
      // Assumption to confirm: Ubuntu x64 8 vCPU, $0.016 per minute.
      'linux-8': 0.016,
      // Assumption to confirm: Ubuntu x64 16 vCPU, $0.032 per minute.
      'linux-16': 0.032,
      // Assumption to confirm: Windows x64 2 vCPU, $0.008 per minute.
      'windows-2': 0.008,
      // Assumption to confirm: Windows x64 4 vCPU, $0.016 per minute.
      'windows-4': 0.016,
      // Assumption to confirm: Windows x64 8 vCPU, $0.032 per minute.
      'windows-8': 0.032,
      // Assumption to confirm: macOS M4 6 vCPU, $0.08 per minute (closest to the 3-4 core GitHub runner).
      macos: 0.08,
      // Assumption to confirm: macOS M4 12 vCPU, $0.16 per minute.
      'macos-12': 0.16,
      // Assumption to confirm: macOS M4 6 vCPU, $0.08 per minute (closest to the 5-core M2 Pro GitHub runner).
      'macos-m2pro': 0.08,
    },
  },
  // Assumption to confirm: an average month has 730 hours (365 × 24 ÷ 12).
  hoursPerMonth: 730,
  // Assumption to confirm: the runner search stops at 100,000 runners.
  maxRunners: 100000,
  // Assumption to confirm: floating-point tolerance for the queue targets.
  tolerance: 1e-9,
  // Assumption to confirm: GitHub-hosted runner list prices in USD per minute.
  runners: {
    // Assumption to confirm: $0.006 per minute.
    'linux-2': { label: 'Linux, 2-core (standard)', perMinute: 0.006 },
    // Assumption to confirm: $0.012 per minute.
    'linux-4': { label: 'Linux, 4-core', perMinute: 0.012 },
    // Assumption to confirm: $0.022 per minute.
    'linux-8': { label: 'Linux, 8-core', perMinute: 0.022 },
    // Assumption to confirm: $0.042 per minute.
    'linux-16': { label: 'Linux, 16-core', perMinute: 0.042 },
    // Assumption to confirm: $0.010 per minute.
    'windows-2': { label: 'Windows, 2-core (standard)', perMinute: 0.01 },
    // Assumption to confirm: $0.022 per minute.
    'windows-4': { label: 'Windows, 4-core', perMinute: 0.022 },
    // Assumption to confirm: $0.042 per minute.
    'windows-8': { label: 'Windows, 8-core', perMinute: 0.042 },
    // Assumption to confirm: $0.062 per minute.
    macos: { label: 'macOS, standard (3 or 4-core)', perMinute: 0.062 },
    // Assumption to confirm: $0.077 per minute.
    'macos-12': { label: 'macOS, 12-core', perMinute: 0.077 },
    // Assumption to confirm: $0.102 per minute.
    'macos-m2pro': { label: 'macOS, 5-core M2 Pro', perMinute: 0.102 },
  },
  // Assumption to confirm: each machine's monthly price in USD and how many runners it hosts.
  machines: {
    // Assumption to confirm: a financed Mac mini costs $75 a month and runs 3 runners.
    macmini: { label: 'Mac mini, financed', monthly: 75, runners: 3 },
    // Assumption to confirm: a Linux desktop or mini PC (8 cores, 32 GB RAM, 1 TB SSD) costs about $720,
    // financed over 12 months at 0% APR (about $60 a month; similar 32 GB/1 TB boxes list for $530-$880 in December 2026),
    // and runs 3 runners (for example three Docker containers of 2 CPU / 4 GB).
    linux: { label: 'Linux computer, financed', monthly: 60, runners: 3 },
  },
  // Assumption to confirm: the simple view's defaults (queue targets are percentages in the UI).
  defaults: {
    // Assumption to confirm: 10,000 CI minutes a month.
    minutes: 10000,
    // Assumption to confirm: Linux jobs by default.
    os: 'linux',
    // Assumption to confirm: jobs average 5 minutes.
    duration: 5,
    // Assumption to confirm: 22 busy days a month.
    busyDays: 22,
    // Assumption to confirm: 10 busy hours a day.
    busyHours: 10,
    // Assumption to confirm: 80% of jobs run in busy hours.
    busyShare: 80,
    // Assumption to confirm: the busiest hour is 1.5× the average.
    peakFactor: 1.5,
    // Assumption to confirm: at most 10% of jobs wait.
    maxWaitProb: 10,
    // Assumption to confirm: mean wait is at most 1 minute.
    maxMeanWait: 1,
    // Assumption to confirm: Mac minis are the default machine.
    machine: 'macmini',
  },
  // Assumption to confirm: the queue targets the presets use (percent and minutes).
  presetQueue: {
    // Assumption to confirm: at most 10% of jobs wait.
    maxWaitProb: 10,
    // Assumption to confirm: mean wait is at most 1 minute.
    maxMeanWait: 1,
  },
  // Assumption to confirm: one-click scenarios; busyShare is a percentage and machine is a key in machines.
  presets: {
    smallTeam: {
      // Assumption to confirm: a small team's label.
      label: 'Small team (20k min)',
      // Assumption to confirm: 20,000 minutes a month.
      minutes: 20000,
      // Assumption to confirm: 4-core Linux runners.
      runner: 'linux-4',
      // Assumption to confirm: jobs average 6 minutes.
      duration: 6,
      // Assumption to confirm: 22 busy days a month.
      busyDays: 22,
      // Assumption to confirm: 10 busy hours a day.
      busyHours: 10,
      // Assumption to confirm: 80% of jobs run in busy hours.
      busyShare: 80,
      // Assumption to confirm: the busiest hour is 1.5× the average.
      peakFactor: 1.5,
      // Assumption to confirm: Mac minis.
      machine: 'macmini',
    },
    agentHeavy: {
      // Assumption to confirm: an agent-heavy fleet's label.
      label: 'Agent-heavy (175k min)',
      // Assumption to confirm: 175,000 minutes a month.
      minutes: 175000,
      // Assumption to confirm: 4-core Linux runners.
      runner: 'linux-4',
      // Assumption to confirm: jobs average 8 minutes.
      duration: 8,
      // Assumption to confirm: 30 busy days a month.
      busyDays: 30,
      // Assumption to confirm: 24 busy hours a day.
      busyHours: 24,
      // Assumption to confirm: 100% of jobs run in busy hours.
      busyShare: 100,
      // Assumption to confirm: the busiest hour is 2.25× the average.
      peakFactor: 2.25,
      // Assumption to confirm: Mac minis.
      machine: 'macmini',
    },
    macos: {
      // Assumption to confirm: a macOS build fleet's label.
      label: 'macOS builds (30k min)',
      // Assumption to confirm: 30,000 minutes a month.
      minutes: 30000,
      // Assumption to confirm: standard macOS runners.
      runner: 'macos',
      // Assumption to confirm: jobs average 10 minutes.
      duration: 10,
      // Assumption to confirm: 22 busy days a month.
      busyDays: 22,
      // Assumption to confirm: 10 busy hours a day.
      busyHours: 10,
      // Assumption to confirm: 80% of jobs run in busy hours.
      busyShare: 80,
      // Assumption to confirm: the busiest hour is 1.5× the average.
      peakFactor: 1.5,
      // Assumption to confirm: Mac minis.
      machine: 'macmini',
    },
  },
  // Assumption to confirm: which preset the page names as the default.
  defaultPreset: 'agentHeavy',
  // Assumption to confirm: the OS toggle maps to these runner sizes.
  osRunners: {
    // Assumption to confirm: Linux jobs use 4-core Linux runners.
    linux: 'linux-4',
    // Assumption to confirm: Windows jobs use 4-core Windows runners.
    windows: 'windows-4',
    // Assumption to confirm: macOS jobs use standard macOS runners.
    macos: 'macos',
  },
  // Assumption to confirm: the minutes slider is logarithmic with 1000 steps from 1,000 to 500,000.
  slider: {
    // Assumption to confirm: 1000 slider steps.
    steps: 1000,
    // Assumption to confirm: the slider starts at 1,000 minutes.
    min: 1000,
    // Assumption to confirm: the slider ends at 500,000 minutes.
    max: 500000,
  },
} as const

export type RunnerID = keyof typeof SETTINGS.runners
export type MachineID = keyof typeof SETTINGS.machines
export type Os = keyof typeof SETTINGS.osRunners
export type PresetID = keyof typeof SETTINGS.presets

export interface PeakInput {
  jobsPerMonth: number
  busyDays: number
  busyHours: number
  busyShare: number
  peakFactor: number
}

export interface SizingInput {
  arrivalsPerMinute: number
  durationMinutes: number
  maxWaitProb: number
  maxMeanWait: number
}

export interface Sizing {
  runners: number
  load: number
  waitProb: number
  meanWait: number
  utilisation: number
}

export interface ScenarioInput {
  minutes: number
  runner: RunnerID | string
  duration: number
  jobsPerMonth?: number | null
  busyDays: number
  busyHours: number
  busyShare: number
  peakFactor: number
  maxWaitProb: number
  maxMeanWait: number
  machineMonthly: number
  runnersPerMachine: number
}

export interface ScenarioResult {
  rate: number
  hosted: number
  blacksmith: number
  bestHosted: number
  jobs: number
  arrivals: number
  sizing: Sizing | null
  invalid: boolean
  machines?: number
  selfHosted?: number
  savings?: number
}

/**
 * Erlang B blocking probability for n servers and an offered load of a Erlangs,
 * by the recursion B(0) = 1, B(k) = a·B(k−1) / (k + a·B(k−1)). Every step stays
 * in [0, 1], so it never overflows the way a·ⁿ/n! does.
 */
export function erlangB(n: number, a: number): number {
  if (!(a > 0)) return 0
  let b = 1
  for (let k = 1; k <= n; k++) b = (a * b) / (k + a * b)
  return b
}

/**
 * Erlang C: the probability that a job has to wait for a free runner, for n
 * runners and an offered load of a Erlangs. 1 when n ≤ a (the queue grows
 * without bound).
 */
export function erlangC(n: number, a: number): number {
  if (!(a > 0)) return 0
  if (n <= a) return 1
  const b = erlangB(n, a)
  return (n * b) / (n - a * (1 - b))
}

/** Mean wait in queue (same unit as the job duration) for n runners, load a and mean job duration h. */
export function meanWait(n: number, a: number, h: number): number {
  if (!(a > 0)) return 0
  if (n <= a) return Infinity
  return (erlangC(n, a) * h) / (n - a)
}

/**
 * Peak-hour arrival rate in jobs per minute. The busy-hour jobs spread over the
 * busy hours of the month, times how much busier the busiest hour is than an
 * average busy hour (at least 1). The other jobs spread over the remaining
 * hours, and the result is whichever rate is higher. Busy hours are capped at
 * the hours in a month; with no hours left over, every job runs in a busy hour.
 */
export function peakArrivalsPerMinute({ jobsPerMonth, busyDays, busyHours, busyShare, peakFactor }: PeakInput): number {
  const hours = Math.min(busyDays * busyHours, SETTINGS.hoursPerMonth)
  if (!(jobsPerMonth > 0) || !(hours > 0)) return 0
  const offHours = SETTINGS.hoursPerMonth - hours
  const share = offHours > 0 ? Math.min(Math.max(busyShare, 0), 1) : 1
  const busyRate = (jobsPerMonth * share * Math.max(peakFactor, 1)) / hours
  const offRate = offHours > 0 ? (jobsPerMonth * (1 - share)) / offHours : 0
  return Math.max(busyRate, offRate) / 60
}

/**
 * The smallest number of runners at which a job waits with probability at most
 * maxWaitProb and the mean wait is at most maxMeanWait minutes. Returns null
 * when even 100,000 runners do not meet both targets.
 */
export function sizeRunners({ arrivalsPerMinute, durationMinutes, maxWaitProb, maxMeanWait }: SizingInput): Sizing | null {
  const a = arrivalsPerMinute * durationMinutes
  if (!(a > 0)) return { runners: 0, load: 0, waitProb: 0, meanWait: 0, utilisation: 0 }
  for (let n = Math.max(1, Math.floor(a) + 1); n <= SETTINGS.maxRunners; n++) {
    const p = erlangC(n, a)
    const w = meanWait(n, a, durationMinutes)
    if (p <= maxWaitProb + SETTINGS.tolerance && w <= maxMeanWait + SETTINGS.tolerance) {
      return { runners: n, load: a, waitProb: p, meanWait: w, utilisation: a / n }
    }
  }
  return null
}

/** Machines and monthly cost for a number of runners. */
export function selfHostedCost({ runners, runnersPerMachine, machineMonthly }: { runners: number; runnersPerMachine: number; machineMonthly: number }): { machines: number; monthly: number } {
  const machines = runners > 0 ? Math.ceil(runners / Math.max(1, Math.floor(runnersPerMachine))) : 0
  return { machines, monthly: machines * machineMonthly }
}

/**
 * The whole calculation for one set of inputs. jobsPerMonth null means "auto":
 * minutes ÷ duration. Shares and probabilities are fractions.
 * invalid is true when there is CI to run but an input that sizing divides by
 * or multiplies with is 0, so the page never shows "0 runners, save 100%".
 */
export function scenario(input: ScenarioInput): ScenarioResult {
  const runnerId = input.runner as RunnerID
  const runner = SETTINGS.runners[runnerId] ?? SETTINGS.runners['linux-4']
  const rate = runner.perMinute
  const hosted = input.minutes * rate
  const blacksmith = input.minutes * (SETTINGS.blacksmith.perMinute[runnerId] ?? SETTINGS.blacksmith.perMinute['linux-4'])
  const bestHosted = Math.min(hosted, blacksmith)
  const jobs = input.jobsPerMonth ?? (input.duration > 0 ? input.minutes / input.duration : 0)
  const arrivals = peakArrivalsPerMinute({
    jobsPerMonth: jobs,
    busyDays: input.busyDays,
    busyHours: input.busyHours,
    busyShare: input.busyShare,
    peakFactor: input.peakFactor,
  })
  const hasLoad = input.minutes > 0 || jobs > 0
  if (hasLoad && !(jobs > 0 && input.duration > 0 && arrivals > 0 && input.maxWaitProb > 0 && input.maxMeanWait > 0)) {
    return { rate, hosted, blacksmith, bestHosted, jobs, arrivals, sizing: null, invalid: true }
  }
  const sizing = sizeRunners({
    arrivalsPerMinute: arrivals,
    durationMinutes: input.duration,
    maxWaitProb: input.maxWaitProb,
    maxMeanWait: input.maxMeanWait,
  })
  if (!sizing) return { rate, hosted, blacksmith, bestHosted, jobs, arrivals, sizing: null, invalid: false }
  const { machines, monthly } = selfHostedCost({
    runners: sizing.runners,
    runnersPerMachine: input.runnersPerMachine,
    machineMonthly: input.machineMonthly,
  })
  return { rate, hosted, blacksmith, bestHosted, jobs, arrivals, sizing, invalid: false, machines, selfHosted: monthly, savings: bestHosted - monthly }
}

/** The scenario a preset describes, with the preset queue targets and its machine. */
export function presetScenario(id: PresetID): ScenarioResult {
  const p = SETTINGS.presets[id]
  const m = SETTINGS.machines[p.machine]
  return scenario({
    minutes: p.minutes,
    runner: p.runner,
    duration: p.duration,
    busyDays: p.busyDays,
    busyHours: p.busyHours,
    busyShare: p.busyShare / 100,
    peakFactor: p.peakFactor,
    maxWaitProb: SETTINGS.presetQueue.maxWaitProb / 100,
    maxMeanWait: SETTINGS.presetQueue.maxMeanWait,
    machineMonthly: m.monthly,
    runnersPerMachine: m.runners,
  })
}

// The minutes slider is logarithmic: position 0..steps maps to min..max
// minutes, rounded to two significant figures so the value reads cleanly.
export function sliderToMinutes(pos: number): number {
  const { steps, min, max } = SETTINGS.slider
  const t = Math.min(Math.max(pos, 0), steps) / steps
  const raw = min * (max / min) ** t
  const unit = 10 ** (Math.floor(Math.log10(raw)) - 1)
  return Math.min(max, Math.max(min, Math.round(raw / unit) * unit))
}

export function minutesToSlider(minutes: number): number {
  const { steps, min, max } = SETTINGS.slider
  const m = Math.min(Math.max(minutes, min), max)
  return Math.round((Math.log(m / min) / Math.log(max / min)) * steps)
}
