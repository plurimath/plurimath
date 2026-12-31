/**
 * remark-plurimath
 *
 * Remark plugin that converts math in Markdown/MDX to MathML (or another
 * Plurimath notation) using `@plurimath/plurimath`.
 *
 * Pair it with `remark-math`, which parses `$...$` into `inlineMath` nodes
 * and `$$...$$` / fenced ```math blocks into `math` nodes. Fenced code blocks
 * whose language is listed in `fenceLanguages` (default `["math"]`) are also
 * converted when `remark-math` is not used.
 *
 * Works with Astro Markdown and MDX (`remarkPlugins: [remarkMath, remarkPlurimath]`).
 */
import { Plurimath } from "@plurimath/plurimath";

/** Notations `@plurimath/plurimath`'s constructor accepts. */
const INPUT_FORMATS = new Set([
  "asciimath",
  "latex",
  "mathml",
  "html",
  "unicode",
  "omml",
  "unitsml",
]);

/** Notations this plugin can write. */
const OUTPUT_FORMATS = new Set([
  "mathml",
  "html",
  "omml",
  "asciimath",
  "latex",
  "unicode",
]);

/** Markup targets are emitted as raw HTML/MDX nodes; the rest as text. */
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

function normalizeNotation(value, aliases) {
  const name = String(value).trim().toLowerCase();
  return aliases.get(name) ?? name;
}

function normalizeOptions(options = {}) {
  const from = normalizeNotation(options.from ?? "latex", INPUT_ALIASES);
  const to = normalizeNotation(options.to ?? "mathml", OUTPUT_ALIASES);
  if (!INPUT_FORMATS.has(from)) {
    throw new RangeError(
      `remark-plurimath: unknown input notation "${options.from}" ` +
        `(supported: ${[...INPUT_FORMATS].sort().join(", ")})`,
    );
  }
  if (!OUTPUT_FORMATS.has(to)) {
    throw new RangeError(
      `remark-plurimath: unknown output notation "${options.to}" ` +
        `(supported: ${[...OUTPUT_FORMATS].sort().join(", ")})`,
    );
  }
  const fenceLanguages = options.fenceLanguages ?? ["math"];
  if (!Array.isArray(fenceLanguages) || fenceLanguages.some((lang) => typeof lang !== "string")) {
    throw new TypeError("remark-plurimath: fenceLanguages must be an array of strings");
  }
  return {
    from,
    to,
    strict: options.strict === true,
    fenceLanguages,
  };
}

const WRITERS = {
  mathml: (formula) => formula.toMathml(),
  html: (formula) => formula.toHtml(),
  omml: (formula) => formula.toOmml(),
  asciimath: (formula) => formula.toAsciimath(),
  latex: (formula) => formula.toLatex(),
  unicode: (formula) => formula.toUnicodemath(),
};

/**
 * Plurimath's MathML writer emits `display="block"` and the formula's
 * display style on the root `<math>` for every formula. Rewrite them to
 * match the Markdown context: inline math gets `display="inline"` and
 * `displaystyle="false"`; display math keeps `display="block"`.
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
  const settings = normalizeOptions({
    from: options.from,
    to: options.to,
    fenceLanguages: options.fenceLanguages ?? [],
  });
  const formula = new Plurimath(source, settings.from);
  const output = WRITERS[settings.to](formula);
  if (settings.to === "mathml") {
    return setMathDisplay(output, options.display === true);
  }
  return output;
}

function convertNode(node, settings, file) {
  const display = node.type === "math" || node.type === "code";
  const source = node.value;
  let output;
  try {
    output = convertMath(source, { from: settings.from, to: settings.to, display });
  } catch (error) {
    const message =
      `remark-plurimath: failed to convert math (${settings.from} -> ${settings.to}): ` +
      `${error.message}`;
    if (settings.strict) {
      throw new Error(message, { cause: error });
    }
    if (file && typeof file.message === "function") {
      file.message(message, node);
    } else {
      console.warn(message);
    }
    return node;
  }
  let replacement;
  if (MARKUP_TARGETS.has(settings.to)) {
    replacement = { type: "html", value: output };
  } else if (display) {
    replacement = { type: "code", lang: settings.to, value: output };
  } else {
    replacement = { type: "text", value: output };
  }
  if (node.position) replacement.position = node.position;
  return replacement;
}

function visitNode(node, settings, file) {
  if (!node || typeof node !== "object") return node;
  if (
    node.type === "math" ||
    node.type === "inlineMath" ||
    (node.type === "code" &&
      typeof node.lang === "string" &&
      settings.fenceLanguages.includes(node.lang))
  ) {
    return convertNode(node, settings, file);
  }
  if (Array.isArray(node.children)) {
    return {
      ...node,
      children: node.children.map((child) => visitNode(child, settings, file)),
    };
  }
  return node;
}

/**
 * Transform an mdast tree: replace `math`, `inlineMath` (from remark-math)
 * and matching fenced `code` nodes with converted nodes. The input tree is
 * not mutated.
 *
 * @param {object} tree mdast root
 * @param {object} [options]
 * @param {object} [file] vfile, used to report non-fatal conversion failures
 * @returns {object}
 */
export function transformTree(tree, options = {}, file) {
  const settings = normalizeOptions(options);
  return visitNode(tree, settings, file);
}

/**
 * Remark plugin entry point.
 *
 * @param {object} [options]
 * @returns {(tree: object, file?: object) => object}
 */
export default function remarkPlurimath(options = {}) {
  const settings = normalizeOptions(options);
  return (tree, file) => visitNode(tree, settings, file);
}
