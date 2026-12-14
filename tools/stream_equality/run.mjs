// Streaming equality with the official parser.
//
// Every program in the test corpus (conformance fixtures, upstream default-library examples, every recorded
// model answer, the examples, and the stream fuzzers' synthetic and random programs) is streamed one
// character at a time into our GDScript OpenUIStreamParser and into @openuidev/lang-core's
// createStreamingParser. After every character, and after the end of the stream, both results are reduced to
// the conformance canonical form (root tree, errors, unresolved, orphans, incomplete, state) and compared.
//
//   node tools/stream_equality/run.mjs [--only <name substring>] [--random 100] [--show 5] [--json report.json]
//
// --random: how many random programs each of the two incremental generators contributes (default 100).
//
// Needs `npm ci --prefix tools` (lang-core 1.3.0) and Godot ($GODOT, else tools/godot, else godot on PATH).
// Exit code 0 only when every prefix of every program matches.
import { spawn } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import readline from "node:readline";
import { fileURLToPath } from "node:url";
import { isDeepStrictEqual } from "node:util";
import { batchParse, canonical, loadLibrary, streamingParser } from "./reference.mjs";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");
const args = process.argv.slice(2);
const option = (name, fallback) => (args.includes(name) ? args[args.indexOf(name) + 1] : fallback);
const only = option("--only", "");
const show = Number(option("--show", "5"));
const reportPath = option("--json", "");

// lang-core logs "[openui] Unexpected unmapped Comp node" for every prefix that streams a Query or Mutation.
const warn = console.warn;
console.warn = (...a) => (String(a[0]).startsWith("[openui]") ? undefined : warn(...a));

const langCoreVersion = JSON.parse(
  fs.readFileSync(path.join(root, "tools/node_modules/@openuidev/lang-core/package.json"), "utf8"),
).version;

function godotBinary() {
  if (process.env.GODOT) return process.env.GODOT;
  const local = path.join(root, "tools/godot");
  if (fs.existsSync(local)) return local;
  return "godot";
}

const LIBRARY_FILES = {
  fixture: "tests/fixtures/library.json",
  intelligent_ui: "addons/openui/library/intelligent_ui.spec.json",
  default: "addons/openui/library/default.spec.json",
  game: "addons/openui/library/game.spec.json",
  world: "addons/openui/library/world.spec.json",
};
const libraries = {};
function library(id) {
  if (!libraries[id]) {
    const spec = JSON.parse(fs.readFileSync(path.join(root, LIBRARY_FILES[id]), "utf8"));
    // Same functions as godot_prefixes.gd: the fixture @Upper, and for host functions lang-core does not
    // ship, a stand-in that returns its first argument.
    libraries[id] = loadLibrary(spec, (name) => {
      if (id === "fixture" && name === "Upper") return ({ text }) => String(text ?? "").toUpperCase();
      const first = Object.keys(spec.schema.functions[name]?.params?.properties ?? {})[0];
      return (fnArgs) => (first === undefined ? null : fnArgs[first] ?? null);
    });
  }
  return libraries[id];
}

// ─── Comparison (fixtures README, "Comparison") ───

const errorKey = (e) => JSON.stringify([e.code, e.statementId ?? null]);
const asSet = (xs) => [...new Set(xs ?? [])].sort();
function differences(expected, actual) {
  const diffs = [];
  if (!isDeepStrictEqual(expected.root ?? null, actual.root ?? null)) diffs.push("root");
  if (!isDeepStrictEqual(expected.errors.map(errorKey).sort(), actual.errors.map(errorKey).sort())) diffs.push("errors");
  if (!isDeepStrictEqual(asSet(expected.unresolved), asSet(actual.unresolved))) diffs.push("unresolved");
  if (!isDeepStrictEqual(asSet(expected.orphans), asSet(actual.orphans))) diffs.push("orphans");
  if (expected.incomplete !== actual.incomplete) diffs.push("incomplete");
  if (!isDeepStrictEqual(expected.state ?? {}, actual.state ?? {})) diffs.push("state");
  return diffs;
}

// ─── Run ───

const godotArgs = ["--headless", "--audio-driver", "Dummy", "--path", root, "-s", "tools/stream_equality/godot_prefixes.gd", "--", "--out", "-"];
if (only) godotArgs.push("--only", only);
if (args.includes("--random")) godotArgs.push("--random", option("--random", "100"));
const godot = spawn(godotBinary(), godotArgs, { stdio: ["ignore", "pipe", "pipe"] });
let godotErrors = "";
godot.stderr.on("data", (d) => { godotErrors += d; });

const totals = { programs: 0, prefixes: 0, ends: 0, mismatches: 0, characters: 0 };
const byLibrary = {};
const failures = [];
let current = null;

function startCase(header) {
  const lib = library(header.library);
  current = {
    name: header.case,
    library: header.library,
    lib,
    chars: Array.from(header.source), // Godot strings index Unicode code points
    parser: streamingParser(lib),
    index: 0,
    ours: null,
    mismatches: 0,
    seen: {},
  };
  totals.programs += 1;
  totals.characters += current.chars.length;
  byLibrary[header.library] ??= { programs: 0, prefixes: 0, mismatches: 0 };
  byLibrary[header.library].programs += 1;
}

function record(kind, expected, actual, prefix) {
  const diffs = differences(expected, actual);
  if (kind === "prefix") { totals.prefixes += 1; byLibrary[current.library].prefixes += 1; }
  else totals.ends += 1;
  if (diffs.length === 0) return;
  totals.mismatches += 1;
  byLibrary[current.library].mismatches += 1;
  current.mismatches += 1;
  totals.byKey ??= {};
  for (const k of diffs) totals.byKey[k] = (totals.byKey[k] ?? 0) + 1;
  if (kind === "end") totals.endMismatches = (totals.endMismatches ?? 0) + 1;
  const signature = diffs.join(",");
  current.seen[signature] = (current.seen[signature] ?? 0) + 1;
  if ((current.seen[signature] <= 2 || kind === "end") && failures.length < 5000) {
    failures.push({ program: current.name, library: current.library, at: kind === "end" ? "end" : prefix, keys: diffs,
      tail: kind === "end" ? "" : current.chars.slice(Math.max(0, prefix - 40), prefix).join(""),
      ...Object.fromEntries(diffs.map((k) => [k, { langCore: expected[k], ours: actual[k] }])) });
  }
}

const selfInconsistent = [];
const lines = readline.createInterface({ input: godot.stdout, crlfDelay: Infinity });
let done = null;
for await (const line of lines) {
  if (!line.startsWith("{") && !line.startsWith('"')) continue; // the engine's banner
  const value = JSON.parse(line);
  if (value && typeof value === "object" && "case" in value) { startCase(value); continue; }
  if (value && typeof value === "object" && "done" in value) { done = value.done; continue; }
  if (value && typeof value === "object" && "end" in value) {
    current.parser.push("", true);
    const streamEnd = canonical(current.lib, current.parser.getResult(true));
    record("end", streamEnd, value.end);
    // Streaming equals parsing (language.md, section 4): lang-core's one-shot parse of the whole text.
    const batch = canonical(current.lib, batchParse(current.lib, current.chars.join("")));
    // Where lang-core's own stream end and batch parse disagree, ours can only equal one of them: such
    // programs are counted and listed apart (ours is held to the stream end above), never dropped.
    const selfDiffs = differences(batch, streamEnd);
    if (selfDiffs.length) selfInconsistent.push({ program: current.name, keys: selfDiffs, reason: "lang-core's stream end differs from its own batch parse" });
    else record("end", batch, value.end);
    continue;
  }
  if (value !== "=") current.ours = value;
  const result = current.parser.push(current.chars[current.index]);
  current.index += 1;
  record("prefix", canonical(current.lib, result), current.ours, current.index);
}
const code = await new Promise((resolve) => (godot.exitCode !== null ? resolve(godot.exitCode) : godot.on("close", resolve)));

if (code !== 0 || done === null || done !== totals.programs) {
  console.error(`Godot side failed (exit ${code}, ${done} of ${totals.programs} programs):\n${godotErrors.slice(-3000)}`);
  process.exit(2);
}

for (const f of failures.slice(0, show)) console.log(JSON.stringify(f, null, 1).slice(0, 4000));
const perProgram = {};
for (const f of failures) perProgram[f.program] = (perProgram[f.program] ?? 0) + 1;
if (failures.length) console.log("mismatching programs:", JSON.stringify(perProgram, null, 1));
if (totals.mismatches) console.log("mismatches by key:", JSON.stringify(totals.byKey));
for (const [id, s] of Object.entries(byLibrary)) console.log(`  ${id}: ${s.programs} programs, ${s.prefixes} prefixes, ${s.mismatches} mismatches`);
console.log(
  `stream equality with @openuidev/lang-core ${langCoreVersion}: ${totals.programs} programs, ${totals.characters} characters streamed one at a time, ` +
  `${totals.prefixes} prefixes + ${totals.ends} end-of-stream checks, ${totals.mismatches} mismatches`,
);
console.log(`lang-core self-inconsistencies (stream end != its own batch parse): ${selfInconsistent.length}`);
for (const s of selfInconsistent) console.log(`  ${s.program}: ${s.keys.join(", ")} (${s.reason})`);
if (reportPath) fs.writeFileSync(reportPath, JSON.stringify({ langCore: langCoreVersion, ...totals, byLibrary, selfInconsistent, failures }, null, 2) + "\n");
process.exit(totals.mismatches === 0 ? 0 : 1);
