# remark-plurimath

A Remark plugin that converts math in Markdown/MDX to MathML (or another
Plurimath notation) using [`@plurimath/plurimath`](https://www.npmjs.com/package/@plurimath/plurimath).
It runs in Astro's Markdown and MDX pipelines, and anywhere else a unified
Remark plugin runs.

The plugin needs no MathJax or KaTeX: browsers render MathML natively. It
converts formulas at build time through the real Plurimath engine.

See [docs/integrations.adoc](../../docs/integrations.adoc) for the overall
integration policy and the other surfaces.

## Install

The package lives in the `plurimath` repository under
`integrations/remark-plurimath`; npm publication is tracked in issue #857.
Install it from the checkout or a packed tarball, together with `remark-math`:

```sh
npm install remark-math
npm install ./path/to/plurimath/integrations/remark-plurimath
```

`remark-math` is an optional peer dependency: without it, the plugin still
converts fenced code blocks whose language is `math` (configurable through
`fenceLanguages`).

## Usage

### Astro

```js
// astro.config.mjs
import { defineConfig } from "astro/config";
import mdx from "@astrojs/mdx";
import remarkMath from "remark-math";
import remarkPlurimath from "remark-plurimath";

export default defineConfig({
  markdown: {
    remarkPlugins: [remarkMath, remarkPlurimath],
  },
  integrations: [mdx()],
});
```

The MDX integration inherits `markdown.remarkPlugins` by default; if you set
`extendMarkdownConfig: false`, pass the plugins in its own `remarkPlugins`
option.

### Unified

```js
import { unified } from "unified";
import remarkParse from "remark-parse";
import remarkMath from "remark-math";
import remarkRehype from "remark-rehype";
import rehypeStringify from "rehype-stringify";
import remarkPlurimath from "remark-plurimath";

const html = await unified()
  .use(remarkParse)
  .use(remarkMath)
  .use(remarkPlurimath, { from: "latex", to: "mathml" })
  .use(remarkRehype, { allowDangerousHtml: true })
  .use(rehypeStringify, { allowDangerousHtml: true })
  .process("Inline $\\frac{a}{b}$ math.");
```

## Nodes converted

- `inlineMath` (remark-math: `$...$`) becomes an `html` node with inline MathML.
- `math` (remark-math: `$$...$$` and fenced ```` ```math ```` blocks) becomes
  an `html` node with block MathML.
- `code` nodes whose `lang` is in `fenceLanguages` (default `["math"]`) are
  converted as display math when `remark-math` is not present.
- Markup targets (`mathml`, `html`, `omml`) produce `html` nodes; text targets
  (`asciimath`, `latex`, `unicode`) produce a `text` node for inline math and a
  `code` node for display math.

The outer `<math>` root attributes are adjusted to the Markdown context:
inline math gets `display="inline"` and `displaystyle="false"`, display math
`display="block"` and `displaystyle="true"`. Plurimath's serializer emits
`display="block"` for every formula; the plugin rewrites only the root
attributes.

## Options

| Option | Default | Meaning |
| --- | --- | --- |
| `from` | `"latex"` | Input notation: `asciimath`, `latex`, `mathml`, `html`, `unicode`, `omml`, `unitsml` (aliases `tex`, `unicodemath`/`umath`, `mathml3`). |
| `to` | `"mathml"` | Output notation: `mathml`, `html`, `omml`, `asciimath`, `latex`, `unicode`. |
| `strict` | `false` | Throw on the first formula that fails to convert. |
| `fenceLanguages` | `["math"]` | Fenced code block languages converted as display math. |

A formula that fails to convert is left unchanged and reported through the
vfile (`file.message`) when one is available, otherwise with `console.warn`.
Set `strict: true` to fail the build instead.

## Build-time execution

The plugin runs where the Markdown/MDX pipeline runs (Node during an Astro
build), where `@plurimath/plurimath` uses the Node parsanol runtime and needs
no WASM initialization. If you run unified in a browser, initialize the
parsanol browser engine first (see the web component README).

The Astro configuration above is documented, not exercised by a full Astro
build in this repository; the smoke test drives the plugin's tree transform
with real mdast nodes and the real Plurimath engine.

## Smoke test

```sh
npm test
```

`test/plugin.test.mjs` uses Node's built-in test runner. It requires
`@plurimath/plurimath` to resolve in `node_modules` (`npm install`).
`fixtures/sample.md` is a small Markdown sample for manual checks.
