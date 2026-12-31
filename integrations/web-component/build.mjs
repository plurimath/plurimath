import { build } from "esbuild";
import { copyFile, mkdir } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.dirname(fileURLToPath(import.meta.url));
const outdir = path.join(root, "dist");

await mkdir(outdir, { recursive: true });

await build({
  entryPoints: [path.join(root, "src/plurimath-math.js")],
  bundle: true,
  format: "esm",
  platform: "browser",
  target: ["es2020"],
  minify: true,
  outfile: path.join(outdir, "plurimath-math.js"),
});

// The bundled parsanol glue fetches `new URL("parsanol_bg.wasm",
// import.meta.url)`, which resolves next to the bundle. Copy the wasm the
// installed parsanol package ships alongside it.
const parsanolEntry = fileURLToPath(import.meta.resolve("parsanol/browser"));
const wasmSource = path.resolve(
  path.dirname(parsanolEntry),
  "../vendor/parsanol-web/parsanol_bg.wasm",
);
await copyFile(wasmSource, path.join(outdir, "parsanol_bg.wasm"));

console.log("built dist/plurimath-math.js and dist/parsanol_bg.wasm");
