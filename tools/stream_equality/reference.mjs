// The official side of the streaming-equality check: @openuidev/lang-core's own streaming parser, evaluated
// and summarized exactly as upstream's conformance runner does it
// (openui packages/lang-core/src/__tests__/conformance.test.ts, "Summary" and evaluateResult). Nothing in
// here is ours except loading a library JSON file.
import * as z from "zod/v4";
import {
  createLibrary,
  createParser,
  createStore,
  createStreamingParser,
  defineComponent,
  evaluate,
  evaluateRoot,
  markReactive,
} from "@openuidev/lang-core";

/** A lang-core library from a LibrarySpec JSON file (library.json, addons/openui/library/*.spec.json). */
export function loadLibrary(spec, functionImpls) {
  const schema = spec.schema;
  const library = {
    ...createLibrary({
      components: Object.entries(spec.components).map(([name, { signature, description }]) => {
        const bindable = new Set([...String(signature).matchAll(/(\w+)\??: \$binding</g)].map((m) => m[1]));
        const props = Object.keys(schema.$defs[name]?.properties ?? {}).map((key) => {
          const s = z.any();
          if (bindable.has(key)) markReactive(s);
          return [key, s];
        });
        return defineComponent({ name, description: description ?? "", props: z.object(Object.fromEntries(props)), component: null });
      }),
      root: spec.root,
    }),
    toJSONSchema: () => schema,
  };
  const functions = Object.fromEntries(
    Object.entries(schema.functions ?? {}).map(([name, f]) => [name, { ...f, fn: functionImpls(name) }]),
  );
  const actionParams = Object.fromEntries(
    Object.entries(schema.actions ?? {}).map(([name, a]) => [name, Object.keys(a.params?.properties ?? {})]),
  );
  return { spec, schema, library, functions, actionParams };
}

function summarizeAction(lib, s, ev) {
  switch (s.type) {
    case "continue_conversation":
      return { action: "ToAssistant", args: s.context == null ? [s.message] : [s.message, s.context] };
    case "open_url":
      return { action: "OpenUrl", args: [s.url] };
    case "set":
      return { action: "Set", args: [s.target, ev(s.valueAST) ?? null] };
    case "reset":
      return { action: "Reset", args: s.targets };
    case "run":
      return { action: "Run", args: [s.statementId] };
    default: {
      const params = s.params ?? {};
      const keys = lib.actionParams[s.name] ?? Object.keys(params);
      return { action: s.name, args: keys.map((k) => summarize(lib, params[k], ev)) };
    }
  }
}

function summarize(lib, v, ev) {
  if (v == null || typeof v !== "object") return v ?? null;
  if (Array.isArray(v)) return v.map((x) => summarize(lib, x, ev));
  if (v.type === "element") {
    const props = Object.entries(v.props)
      .map(([k, pv]) => [k, summarize(lib, pv, ev)])
      .filter(([, s]) => s !== null);
    return { type: v.typeName, props: Object.fromEntries(props) };
  }
  if (Array.isArray(v.steps)) return { actions: v.steps.map((s) => summarizeAction(lib, s, ev)) };
  if (v.__reactive === "assign") return { $binding: v.target };
  return Object.fromEntries(Object.entries(v).map(([k, pv]) => [k, summarize(lib, pv, ev)]));
}

const json = (v) => (v === undefined ? v : JSON.parse(JSON.stringify(v)));

/** The canonical result (fixtures README, "How the tree is summarized") of one ParseResult. */
export function canonical(lib, result) {
  const store = createStore();
  store.initialize(result.stateDeclarations ?? {}, {});
  const ctx = {
    getState: (name) => store.get(name) ?? null,
    resolveRef: (name) => {
      const q = result.queryStatements.find((s) => s.statementId === name);
      if (q) return q.defaultsAST ? evaluate(q.defaultsAST, ctx) : null;
      const m = result.mutationStatements.some((s) => s.statementId === name);
      return m ? { status: "idle", data: null, error: null } : null;
    },
    functions: lib.functions,
    actions: lib.schema.actions,
  };
  const runtimeErrors = [];
  const tree = evaluateRoot(result, { ctx, library: lib.library, store, errors: runtimeErrors });
  const errorObjects = [
    ...result.meta.errors.map((e) => ({ source: "parser", ...e, path: e.path || undefined })),
    ...runtimeErrors,
  ];
  return json({
    root: summarize(lib, tree, (ast) => evaluate(ast, ctx)),
    errors: errorObjects.map(({ code, statementId }) => ({ code, statementId })),
    unresolved: result.meta.unresolved,
    orphans: result.meta.orphaned,
    incomplete: result.meta.incomplete,
    state: result.stateDeclarations ?? {},
  });
}

export const streamingParser = (lib) => createStreamingParser(lib.schema, lib.spec.root);
export const batchParse = (lib, text) => createParser(lib.schema, lib.spec.root).parse(text);
