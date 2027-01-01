/**
 * <plurimath-math> custom element.
 *
 * Converts math written as element text (or a `value` attribute) through
 * Plurimath and renders the result in place:
 *
 *   <plurimath-math from="latex">\frac{a}{b}</plurimath-math>
 *   <plurimath-math display="block" from="asciimath">x^2 + 1</plurimath-math>
 *
 * The default target is MathML, rendered natively by the browser without
 * MathJax. The browser parsanol engine must be loaded once before a
 * conversion runs: the element awaits `initialize()` itself (the bundled
 * module loads `parsanol_bg.wasm` next to the bundle), and server-side
 * callers can `await initialize(wasmBytes)` before calling the synchronous
 * `convertMath`.
 *
 * Exports `initialize` (parsanol's browser initializer), `convertMath`, and
 * `PlurimathMathElement`; the element is defined as `plurimath-math` when a
 * DOM is present.
 */
import { Plurimath } from "@plurimath/plurimath";
import { initialize } from "parsanol/browser";

export { initialize };

const INPUT_FORMATS = new Set([
  "asciimath",
  "latex",
  "mathml",
  "html",
  "unicode",
  "omml",
  "unitsml",
]);

const OUTPUT_FORMATS = new Set([
  "mathml",
  "html",
  "omml",
  "asciimath",
  "latex",
  "unicode",
]);

const MARKUP_TARGETS = new Set(["mathml", "html", "omml"]);

const INPUT_ALIASES = new Map([
  ["tex", "latex"],
  ["unicodemath", "unicode"],
  ["umath", "unicode"],
  ["mathml3", "mathml"],
]);

const OUTPUT_ALIASES = new Map([
  ["tex", "latex"],
  ["unicodemath", "unicode"],
  ["umath", "unicode"],
]);

const WRITERS = {
  mathml: (formula) => formula.toMathml(),
  html: (formula) => formula.toHtml(),
  omml: (formula) => formula.toOmml(),
  asciimath: (formula) => formula.toAsciimath(),
  latex: (formula) => formula.toLatex(),
  unicode: (formula) => formula.toUnicodemath(),
};

function normalizeNotation(value, aliases) {
  const name = String(value).trim().toLowerCase();
  return aliases.get(name) ?? name;
}

/**
 * Plurimath's MathML writer emits `display="block"` (and the formula's
 * display style) on the root `<math>` for every formula. Rewrite the root
 * attributes to match the element context: `display="inline"` and
 * `displaystyle="false"` unless `display` is true.
 */
function setMathDisplay(xml, display) {
  const displayValue = display ? "block" : "inline";
  const styleValue = display ? "true" : "false";
  return xml.replace(/<math\b[^>]*>/, (tag) =>
    tag
      .replace(/display="(?:block|inline)"/, `display="${displayValue}"`)
      .replace(/displaystyle="(?:true|false)"/, `displaystyle="${styleValue}"`),
  );
}

/**
 * Convert one math source string to the requested notation.
 *
 * @param {string} source
 * @param {{ from?: string, to?: string, display?: boolean }} [options]
 * @returns {string}
 */
export function convertMath(source, options = {}) {
  const from = normalizeNotation(options.from ?? "latex", INPUT_ALIASES);
  const to = normalizeNotation(options.to ?? "mathml", OUTPUT_ALIASES);
  if (!INPUT_FORMATS.has(from)) {
    throw new RangeError(
      `plurimath-math: unknown input notation "${options.from}" ` +
        `(supported: ${[...INPUT_FORMATS].sort().join(", ")})`,
    );
  }
  if (!OUTPUT_FORMATS.has(to)) {
    throw new RangeError(
      `plurimath-math: unknown output notation "${options.to}" ` +
        `(supported: ${[...OUTPUT_FORMATS].sort().join(", ")})`,
    );
  }
  const formula = new Plurimath(source, from);
  const output = WRITERS[to](formula);
  return to === "mathml" ? setMathDisplay(output, options.display === true) : output;
}

const BaseElement = typeof HTMLElement !== "undefined" ? HTMLElement : class {};

export class PlurimathMathElement extends BaseElement {
  static get observedAttributes() {
    return ["value", "from", "to", "display"];
  }

  constructor() {
    super();
    this._source = null;
    this._renderToken = 0;
  }

  connectedCallback() {
    this.render();
  }

  attributeChangedCallback(name, oldValue, newValue) {
    if (oldValue === newValue) return;
    if (name === "value") this._source = null;
    if (this.isConnected) this.render();
  }

  get from() {
    return this.getAttribute("from") || "latex";
  }

  get to() {
    return this.getAttribute("to") || "mathml";
  }

  get display() {
    const display = this.getAttribute("display");
    if (display === null) return false;
    return display !== "inline" && display !== "false";
  }

  get source() {
    if (this._source === null) {
      const value = this.getAttribute("value");
      // An SSR-rendered element carries `value` plus pre-rendered MathML
      // children, so only fall back to textContent when no value is set.
      const text = value ?? (this.textContent || "");
      this._source = text.trim();
    }
    return this._source;
  }

  render() {
    const source = this.source;
    if (!source) return Promise.resolve();
    const token = ++this._renderToken;
    return initialize()
      .then(() => {
        if (token !== this._renderToken) return;
        this.renderSource(source);
      })
      .catch((error) => {
        if (token !== this._renderToken) return;
        this.setAttribute("data-plurimath-state", "error");
        this.setAttribute("data-plurimath-error", error.message);
      });
  }

  renderSource(source) {
    try {
      const output = convertMath(source, {
        from: this.from,
        to: this.to,
        display: this.display,
      });
      if (MARKUP_TARGETS.has(normalizeNotation(this.to, OUTPUT_ALIASES))) {
        this.innerHTML = output;
      } else {
        this.textContent = output;
      }
      this.setAttribute("data-plurimath-state", "ok");
      this.removeAttribute("data-plurimath-error");
    } catch (error) {
      this.setAttribute("data-plurimath-state", "error");
      this.setAttribute("data-plurimath-error", error.message);
      this.textContent = source;
    }
  }
}

/**
 * Guarded registration; a no-op in Node/SSR where `customElements` is absent.
 */
export function definePlurimathMath(tagName = "plurimath-math") {
  if (typeof customElements === "undefined") return false;
  if (customElements.get(tagName)) return false;
  customElements.define(tagName, PlurimathMathElement);
  return true;
}

definePlurimathMath();
