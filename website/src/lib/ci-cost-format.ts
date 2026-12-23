/** Display formatting shared by the calculator's client chunks. */

export const int = (v: number): string => Math.round(v).toLocaleString('en-US')

export function num(value: string): number {
  const v = Number.parseFloat(value.replace(/[,\s]/g, ''))
  return Number.isFinite(v) && v >= 0 ? v : 0
}

export const usd = (v: number): string => v.toLocaleString('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 })

// 0.1 as a fraction is 10%: below that, one decimal keeps small shares readable.
export const pct = (v: number): string => `${(v * 100).toFixed(v < 0.1 ? 1 : 0)}%`

export const mins = (v: number): string => (v < 1 ? `${Math.round(v * 60)} s` : `${v.toFixed(1)} min`)

export const plural = (n: number, one: string, many: string): string => `${int(n)} ${n === 1 ? one : many}`

export function dateLabel(date: string): string {
  return new Date(`${date}T00:00:00Z`).toLocaleDateString('en-US', {
    year: 'numeric',
    month: 'long',
    day: 'numeric',
    timeZone: 'UTC',
  })
}
