# `<plurimath-math>` web component

A self-contained custom element that converts math with Plurimath and renders
MathML natively in the browser, with no MathJax or KaTeX dependency.

```html
<script type="module" src="./dist/plurimath-math.js"></script>
<p>Inline LaTeX: <plurimath-math from="latex">\frac{a}{b}</plurimath-math></p>
<plurimath-math display="block" from="asciimath">x^2 + 1</plurimath-math>
```

The element's engine is the native TypeScript `@plurimath/plurimath` build
(grammars compiled to Parsanol WASM). `build.mjs` bundles the element and the
engine into `dist/plurimath-math.js` and copies the `parsanol_bg.wasm` runtime
next to it.

See [docs/integrations.adoc](../../docs/integrations.adoc) for the overall
integration policy and the other surfaces.

## Build

```sh
npm install
npm run build     # -> dist/plurimath-math.js + dist/parsanol_bg.wasm
npm test          # build, then run the browser-free smoke test
```

Serve both files from your site (same directory): the parsanol glue fetches
`parsanol_bg.wasm` relative to `plurimath-math.js` on first conversion. Serve
`.wasm` with the `application/wasm` MIME type for streaming instantiation
(browsers fall back to `WebAssembly.instantiate` otherwise).

The bundle is large (about 15 MB minified JavaScript plus a 2.8 MB wasm file)
because it carries the LaTeX, UnicodeMath and AsciiMath grammars; the same
engine backs the plurimath.org demo. Per-notation code splitting and a
published CDN bundle are follow-ups tracked in issue #857.

## Demo

`demo.html` exercises inline/display LaTeX, AsciiMath, the `value` attribute,
a text target (`to="latex"`), and an invalid formula. After `npm run build`,
serve this directory (for example `python3 -m http.server`) and open
`demo.html` in a browser with native MathML support.

## Attributes

| Attribute | Default | Meaning |
| --- | --- | --- |
| `from` | `latex` | Input notation: `asciimath`, `latex`, `mathml`, `html`, `unicode`, `omml`, `unitsml`. |
| `to` | `mathml` | Output notation: `mathml`, `html`, `omml`, `asciimath`, `latex`, `unicode`. |
| `display` | inline | `block` renders block math (`display="block"`, `displaystyle="true"`); omit or use `inline` for inline math. |
| `value` | element text | Source text. Use it with server-rendered MathML children so hydration reads the attribute instead of the rendered markup. |

The element reads its source from `value` when present, otherwise from its
text content. Changing an observed attribute re-renders. A formula that fails
to convert leaves the source text in place and sets `data-plurimath-state="error"`
and `data-plurimath-error` to the message; successful renders set
`data-plurimath-state="ok"`.

Source text is taken verbatim from text content, so escape `<`, `>` and `&` as
HTML (or put the source in the `value` attribute).

## JavaScript and server-side rendering

```js
import { convertMath, initialize } from "./dist/plurimath-math.js";

// Browser: initialize() fetches parsanol_bg.wasm next to the module.
await initialize();
const mathml = convertMath("\\frac{a}{b}", { from: "latex", display: false });

// Node/SSR: pass the wasm bytes (read from dist/parsanol_bg.wasm).
await initialize(await readFile("./dist/parsanol_bg.wasm"));
const latex = convertMath("x^2 + 1", { from: "asciimath", to: "latex" });
```

`convertMath(source, { from, to, display })` is synchronous once the engine is
initialized; the element calls `initialize()` itself. Without a DOM the module
still imports cleanly and only registers the element when `customElements`
exists, so the same bundle runs in Node for SSR. The root `<math>` element's
`display` and `displaystyle` attributes are rewritten for the inline/block
context; the MathML content comes from Plurimath.

React, Vue and Svelte wrappers are not shipped; the custom element can be used
directly in those frameworks. Wrappers are tracked in issue #857.

## Smoke test

`test/smoke.mjs` runs in Node with a minimal DOM shim. It imports the built
bundle, initializes the WASM engine, checks the conversion API and the element
lifecycle (inline/display rendering, `value` updates, text targets, error
state), and spawns a DOM-free child process to check the SSR import path.
