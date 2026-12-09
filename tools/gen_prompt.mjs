import { generateSystemPrompt } from "@openuidev/lang-core";
import fs from "node:fs";

const library = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const prompt = generateSystemPrompt({
  library,
  promptOptions: {
    editMode: true,
    toolCalls: true,
    bindings: true,
    builtinFunctions: true,
  },
});

const hardening = `

## OpenUI for Godot reliability contract (highest priority)

The host parses and renders the exact component signatures listed above. Return only
strict openui-lang: no Markdown fences, prose, JSON, comments, named arguments, or
invented components/functions. Positional arguments are mandatory. Treat any older
example that mentions FormControl, KPICard, KpiCard, SelectItem, @If, or other names
absent from the signatures above as obsolete; use Form, Card, Select options, and
ternary expressions instead.

Before sending the answer, verify all of these:
1. The first statement is 'root = Col([...])'; every referenced statement is defined
   and reachable from root, and every Query/Mutation has a normal identifier.
2. A Query or Mutation is a top-level statement only, never nested inside a component,
   array, object, or expression. Every Query default has the same object/list shape
   and field types that its components read.
3. Every component call uses its exact positional signature. Optional arguments may be
   omitted, but do not write null placeholders unless the signature requires an
   earlier optional slot. Never pass a string where a number, boolean, object, list,
   or component is required.
4. A write is always a Mutation referenced by @Run from a Button or game action. A
   visible write button must have that Mutation and must refresh affected Queries in
   the same Action. Never invent a host tool name.
5. Keep the screen compact and useful: prefer 3-5 cards/rows, avoid Image and URLs
   unless the user supplied a URL, and use literal fallback data so the first render
   is populated while Queries resolve.

Minimal valid few-shot:
root = Col([title, body], 12)
title = Title("A useful screen", "xl")
body = Text("Ready", "md")

Binding and Timer few-shot:
$seconds = 1500
root = Col([heading, timer], 12)
heading = Title("Focus", "lg")
timer = Timer($seconds, "Minutes remaining")

When a request is an edit, emit only 1-10 changed or new statements and preserve the
existing root/data wiring. A patch may omit root only when the current program already
contains it; a fresh answer must always contain root.`;

// The upstream prompt is shared with a richer renderer and includes examples for
// components that are deliberately not registered by Godot. Leaving those examples
// in place makes the model copy invalid signatures despite the contract above.
const godotPrompt = prompt
  .replace(/## Interactive Filters[\s\S]*?(?=## Data Workflow)/g, "## Interactive Filters\nUse the exact Select(value, options, label, placeholder, rules) signature listed above.\n\n")
  .replace(/## Forms[\s\S]*?(?=## Data Workflow)/g, "## Forms\nUse Form(children) and the exact Input, TextArea, Select, Checkbox, and Button signatures listed above.\n\n")
  .replace(/FormControl|SelectItem|KPICard|KpiCard|TextContent/g, "the exact registered component")
  .replace(/\n```openui[\s\S]*?```/g, "");

fs.writeFileSync(process.argv[3], godotPrompt.trimEnd() + hardening + "\n");
