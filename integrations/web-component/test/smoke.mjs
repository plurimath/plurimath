import test from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));

// Minimal DOM surface so the built bundle can run in Node without a browser:
// the element only touches attributes, textContent and innerHTML.
class FakeHTMLElement {
  constructor() {
    this.attributes = new Map();
    this.textContent = "";
    this.isConnected = false;
    this._html = "";
  }

  getAttribute(name) {
    return this.attributes.has(name) ? this.attributes.get(name) : null;
  }

  setAttribute(name, value) {
    const old = this.getAttribute(name);
    this.attributes.set(name, String(value));
    const observed = this.constructor.observedAttributes ?? [];
    if (old !== String(value) && observed.includes(name)) {
      this.attributeChangedCallback?.(name, old, String(value));
    }
  }

  hasAttribute(name) {
    return this.attributes.has(name);
  }

  removeAttribute(name) {
    this.attributes.delete(name);
  }

  get innerHTML() {
    return this._html;
  }

  set innerHTML(value) {
    this._html = String(value);
  }
}

const registry = new Map();
globalThis.HTMLElement = FakeHTMLElement;
globalThis.customElements = {
  get: (name) => registry.get(name),
  define: (name, ctor) => {
    registry.set(name, ctor);
  },
};

const mod = await import("../dist/plurimath-math.js");
const wasm = await readFile(path.join(root, "dist/parsanol_bg.wasm"));
await mod.initialize(wasm);

const Element = registry.get("plurimath-math");
const flush = () => new Promise((resolve) => setImmediate(resolve));

async function connectedElement(attributes = {}, text = "") {
  const el = new Element();
  for (const [name, value] of Object.entries(attributes)) {
    el.setAttribute(name, value);
  }
  el.textContent = text;
  el.isConnected = true;
  await el.connectedCallback();
  await flush();
  return el;
}

test("bundle registers <plurimath-math> and exports the browser API", () => {
  assert.equal(typeof mod.convertMath, "function");
  assert.equal(typeof mod.initialize, "function");
  assert.equal(typeof Element, "function");
});

test("convertMath produces inline and block MathML", () => {
  const inline = mod.convertMath("\\frac{a}{b}", { from: "latex" });
  assert.match(inline, /<mfrac>/);
  assert.match(inline, /display="inline"/);
  assert.match(inline, /displaystyle="false"/);
  const block = mod.convertMath("x^2 + 1", {
    from: "asciimath",
    to: "mathml",
    display: true,
  });
  assert.match(block, /<msup>/);
  assert.match(block, /display="block"/);
});

test("convertMath converts AsciiMath to LaTeX", () => {
  assert.equal(
    mod.convertMath("x^2 + 1", { from: "asciimath", to: "latex" }),
    "x^{2} + 1",
  );
});

test("element renders inline MathML from its text content", async () => {
  const el = await connectedElement({ from: "latex" }, "\\frac{a}{b}");
  assert.match(el.innerHTML, /<mfrac>/);
  assert.match(el.innerHTML, /display="inline"/);
  assert.equal(el.getAttribute("data-plurimath-state"), "ok");
});

test("display='block' renders block MathML", async () => {
  const el = await connectedElement({ from: "asciimath", display: "block" }, "x^2 + 1");
  assert.match(el.innerHTML, /<msup>/);
  assert.match(el.innerHTML, /display="block"/);
});

test("value attribute re-renders when changed", async () => {
  const el = await connectedElement({ value: "x^2" });
  assert.match(el.innerHTML, /<msup>/);
  el.setAttribute("value", "\\frac{a}{b}");
  await flush();
  assert.match(el.innerHTML, /<mfrac>/);
});

test("text targets replace the element text", async () => {
  const el = await connectedElement({ from: "asciimath", to: "latex", value: "x^2 + 1" });
  assert.equal(el.textContent, "x^{2} + 1");
});

test("unconvertible source keeps the source text and records the error", async () => {
  const el = await connectedElement({ from: "latex" }, "\\frac{a}{b");
  assert.equal(el.getAttribute("data-plurimath-state"), "error");
  assert.ok(el.getAttribute("data-plurimath-error").length > 0);
  assert.equal(el.textContent, "\\frac{a}{b");
});

test("bundle imports without DOM globals (SSR/Node)", () => {
  const script = [
    "import { readFile } from 'node:fs/promises';",
    "const m = await import('./dist/plurimath-math.js');",
    "await m.initialize(await readFile('./dist/parsanol_bg.wasm'));",
    "console.log(m.convertMath('x^2', { from: 'asciimath', to: 'latex' }));",
  ].join("\n");
  const result = spawnSync(process.execPath, ["--input-type=module", "-e", script], {
    cwd: root,
    encoding: "utf8",
  });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.stdout.trim(), "x^{2}");
});
