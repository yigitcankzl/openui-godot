# Stream equality with @openuidev/lang-core

`tools/stream_equality/run.mjs` checks that the GDScript OpenUI Lang implementation
(`addons/openui/lang/`) and the official `@openuidev/lang-core` 1.3.0 agree on **every prefix** of
every program, as a model would stream it one character at a time.

## What is compared

For each program, Godot (`tools/stream_equality/godot_prefixes.gd`) feeds `OpenUIStreamParser.push()`
one character at a time and prints its result after every character; Node feeds the same characters
to lang-core's `createStreamParser` and compares the two results after every character. At the end
of each program it also compares our `end()` with lang-core's stream end and with lang-core's
one-shot `createParser().parse()` of the whole text.

The comparison (`canonical()` in `tools/stream_equality/reference.mjs`) covers:

- `root`: the evaluated element tree (type, props, statementId), as lang-core's renderer sees it
- `errors`: code and statementId of every error, as a multiset
- `unresolved` and `orphans`, as sets
- `incomplete`
- `state`: the state declarations (`$name` defaults and implicit nulls)

The corpus: the 71 conformance fixtures (with their recorded chunkings), the default library's
examples, every `.oui` / `.ouirec` under `examples/` and `addons/` (game, world, intelligent UI
libraries), the stream fuzzer's edge and malformed programs, and random programs from the two
incremental test generators (`tests/incremental_equiv.gd`, `tests/incremental_view.gd`; 100 each by
default, `--random N` to change).

## Rerun

```sh
export GODOT=/path/to/godot   # Godot 4.7
npm ci --prefix tools
node tools/stream_equality/run.mjs [--only <name substring>] [--random 100] [--show 5] [--json report.json]
```

It exits non-zero on any mismatch. CI runs it after the test suite (`.github/workflows/tests.yml`).

## Numbers

```
stream equality with @openuidev/lang-core 1.3.0: 360 programs, 117326 characters streamed one at a time,
117326 prefixes + 720 end-of-stream checks, 0 mismatches
lang-core self-inconsistencies (stream end != its own batch parse): 0
```

Before the port (commit 7b8e692, 240 programs, 92,946 prefixes) 37,812 prefixes differed.

## lang-core self-inconsistencies

Where lang-core's own stream end differs from its batch parse of the same text, ours can only match
one of them; `run.mjs` holds ours to the stream end, counts such programs apart and lists them with a
reason. On this corpus there are none.

## How the implementation matches

`addons/openui/lang/` ports lang-core's pipeline: preprocessing (fences, comments), auto-closing,
tokenizing, statement splitting and classification (`openui_lexer.gd`, `openui_parser.gd`),
materialization with schema validation (`openui_materializer.gd`, `openui_schema_check.gd`),
evaluation and builtins (`openui_evaluator.gd`), result building (`openui_program.gd`) and the
streaming parser (`openui_stream_parser.gd`). While streaming, a lowering that met no unresolved or
cyclic reference is cached with its trace and replayed on later pushes, so a push lowers only new or
changed statements and whatever references them.
