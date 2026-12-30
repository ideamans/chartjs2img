// Minimal DOM globals for the skia rendering engine.
//
// A handful of Chart.js community plugins reach for browser globals that
// don't exist in Node/Bun, all at RENDER time (not module-eval time):
//   - chartjs-chart-graph (force / tree)  -> requestAnimationFrame
//   - chartjs-chart-wordcloud             -> document.createElement('canvas')
//   - chartjs-chart-venn                  -> window.Path2D
//
// This is exposed as a CALLED function (not a bare side-effect import) on
// purpose: the package is published with "sideEffects" scoped tightly, and a
// side-effect-only module gets tree-shaken out of the `bun build --compile`
// binary. An imported-and-invoked function survives. `renderSkia` calls it
// before creating any chart, so the globals are always in place in time.
//
// Everything is guarded so a real browser/Electron host (or a prior polyfill)
// is never clobbered. Defining `window`/`document` would normally make
// Chart.js pick DomPlatform; the skia engine forces `platform: BasicPlatform`
// on every chart to stay on the headless code path regardless.
import { Canvas, Path2D } from 'skia-canvas'

let installed = false

/** Install the DOM globals the bundled plugins need (idempotent). */
export function installSkiaPolyfills(): void {
  if (installed) return
  installed = true

  const g = globalThis as unknown as Record<string, unknown>

  if (typeof g.requestAnimationFrame === 'undefined') {
    g.requestAnimationFrame = (cb: (t: number) => void) => setTimeout(() => cb(performance.now()), 16)
    g.cancelAnimationFrame = (id: unknown) => clearTimeout(id as ReturnType<typeof setTimeout>)
  }

  if (typeof g.Path2D === 'undefined') {
    g.Path2D = Path2D
  }

  if (typeof g.window === 'undefined') {
    // venn probes `window.Path2D`; a real skia Path2D (which parses SVG path
    // strings) lets it render its arc-slice fills faithfully. It threw
    // (`this.native[fn]`) in binaries made with Bun 1.3.0's plain
    // `bun build --compile`; the ahead-of-time compiled release binary
    // renders it, which scripts/test-binary.sh checks.
    g.window = { Path2D }
  }

  if (typeof g.document === 'undefined') {
    g.document = {
      createElement: (tag: string) => (tag === 'canvas' ? new Canvas(1, 1) : {}),
      fonts: { addEventListener() {}, ready: Promise.resolve() },
    }
  }
}
