/** Prefix for plain `<img>`/`<a>`/fetch URLs inside a release snapshot (next/link adds it by itself). */
export const BASE = process.env.NEXT_PUBLIC_BASE_PATH ?? ''
/** A path on this site. Browsers read `/\host` and `/<tab>/host` like `//host`, as another site. */
export const isSitePath = (p: string): boolean => /^\/(?![/\\\t\n\r])/.test(p)
export const withBase = (p: string): string => (isSitePath(p) ? BASE + p : p)
export const DOCS_VERSION = process.env.NEXT_PUBLIC_DOCS_VERSION ?? ''
