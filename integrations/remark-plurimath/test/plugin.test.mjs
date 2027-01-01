import test from "node:test";
import assert from "node:assert/strict";
import remarkPlurimath, { convertMath, transformTree } from "../index.js";

test("convertMath converts LaTeX to inline MathML", () => {
  const mathml = convertMath("\\frac{a}{b}", { from: "latex", to: "mathml" });
  assert.match(mathml, /^<math\b/);
  assert.match(mathml, /display="inline"/);
  assert.match(mathml, /<mfrac>/);
});

test("convertMath converts display LaTeX to block MathML", () => {
  const mathml = convertMath("x^2 + 1", {
    from: "latex",
    to: "mathml",
    display: true,
  });
  assert.match(mathml, /display="block"/);
  assert.match(mathml, /<msup>/);
});

test("convertMath converts AsciiMath to LaTeX", () => {
  assert.equal(
    convertMath("x^2 + 1", { from: "asciimath", to: "latex" }),
    "x^{2} + 1",
  );
});

test("plugin transforms inlineMath and math nodes into html nodes", () => {
  const tree = {
    type: "root",
    children: [
      {
        type: "paragraph",
        children: [
          { type: "text", value: "Let " },
          { type: "inlineMath", value: "x^2" },
          { type: "text", value: " hold." },
        ],
      },
      { type: "math", value: "\\frac{a}{b}" },
    ],
  };
  const output = remarkPlurimath()(tree);
  const inline = output.children[0].children[1];
  assert.equal(inline.type, "html");
  assert.match(inline.value, /display="inline"/);
  assert.match(inline.value, /displaystyle="false"/);
  assert.match(inline.value, /<msup>/);
  const block = output.children[1];
  assert.equal(block.type, "html");
  assert.match(block.value, /display="block"/);
  assert.match(block.value, /<mfrac>/);
  assert.equal(tree.children[0].children[1].type, "inlineMath");
});

test("plugin converts fenced math code nodes", () => {
  const tree = {
    type: "root",
    children: [
      { type: "code", lang: "math", value: "x^2" },
      { type: "code", lang: "js", value: "x^2" },
    ],
  };
  const output = transformTree(tree);
  assert.equal(output.children[0].type, "html");
  assert.match(output.children[0].value, /<msup>/);
  assert.deepEqual(output.children[1], tree.children[1]);
});

test("supports AsciiMath source", () => {
  const output = transformTree(
    { type: "root", children: [{ type: "inlineMath", value: "x^2" }] },
    { from: "asciimath" },
  );
  assert.equal(output.children[0].type, "html");
  assert.match(output.children[0].value, /<msup>/);
});

test("leaves unconvertible math in place and reports a warning", () => {
  const messages = [];
  const file = {
    message(message) {
      messages.push(message);
    },
  };
  const tree = {
    type: "root",
    children: [{ type: "inlineMath", value: "\\frac{a}{b" }],
  };
  const output = remarkPlurimath()(tree, file);
  assert.equal(output.children[0].type, "inlineMath");
  assert.equal(messages.length, 1);
  assert.match(messages[0], /failed to convert math/);
});

test("strict mode throws on unconvertible math", () => {
  const tree = {
    type: "root",
    children: [{ type: "inlineMath", value: "\\frac{a}{b" }],
  };
  assert.throws(
    () => remarkPlurimath({ strict: true })(tree),
    /failed to convert math/,
  );
});

test("rejects unknown notations", () => {
  assert.throws(() => remarkPlurimath({ to: "json" }), /unknown output notation/);
  assert.throws(() => remarkPlurimath({ from: "nope" }), /unknown input notation/);
});
