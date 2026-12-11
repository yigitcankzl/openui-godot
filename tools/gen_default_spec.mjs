// Generates the OpenUI default component library files from the published
// @openuidev/react-ui package (the same openuiLibrary.tsx that the vendored
// upstream builds), so names, positional order and descriptions stay exact.
//
// Usage (from the repository root, after `npm install --prefix tools`):
//   node tools/gen_default_spec.mjs
// Writes:
//   addons/openui/library/default.spec.json   openuiLibrary.toSpec() plus id "openui-default"
//   addons/openui/library/default.prompt.txt  openuiLibrary.prompt() with the upstream prompt options
//   tests/fixtures/default_library_examples.json  the upstream prompt examples, used as a render corpus
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const genui = await import("@openuidev/react-ui/genui-lib");
const library = genui.openuiLibrary;

// The id lets OpenUIComponentRegistry pick the default-library renderers for names that the
// Intelligent UI library also uses with other signatures (Card, Col, Text, Button, Input, ...).
const spec = { id: "openui-default", ...library.toSpec() };
fs.writeFileSync(path.join(root, "addons/openui/library/default.spec.json"), JSON.stringify(spec, null, 2) + "\n");

const prompt = library.prompt({ ...genui.openuiPromptOptions, toolCalls: true, bindings: true, editMode: true });
fs.writeFileSync(path.join(root, "addons/openui/library/default.prompt.txt"), prompt.trimEnd() + "\n");

const examples = genui.openuiExamples.map((text) => {
  const [title, ...rest] = text.split("\n");
  return { title: title.replace(/:$/, ""), program: rest.join("\n").trim() };
});
fs.writeFileSync(
  path.join(root, "tests/fixtures/default_library_examples.json"),
  JSON.stringify({ source: "@openuidev/react-ui openuiExamples (MIT, see LICENSE.openui)", examples }, null, 2) + "\n",
);
console.log(`default library: ${Object.keys(spec.components).length} components, prompt ${prompt.length} chars, ${examples.length} examples`);
