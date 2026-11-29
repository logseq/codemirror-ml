import assert from "node:assert/strict"
import {execFileSync} from "node:child_process"
import {writeFileSync} from "node:fs"
import vm from "node:vm"
import {NodeProp} from "@lezer/common"
import {buildParser, buildParserFile} from "@lezer/generator"
import {fileTests} from "@lezer/generator/test"
import {ExternalTokenizer} from "@lezer/lr"
import ts from "typescript"

const generatorCommit = "fb36fac862d045f012c45b0162c8cd826e5529c0"
const upstream = process.argv[2]
if (!upstream) throw new Error("Pass the pinned lezer/generator checkout as the only argument.")
assert.equal(execFileSync("git", ["-C", upstream, "rev-parse", "HEAD"], {encoding: "utf8"}).trim(), generatorCommit)
const upstreamFile = path => execFileSync("git", ["-C", upstream, "show", "HEAD:test/" + path], {encoding: "utf8"})
const output = new URL("../../../test/upstream/lezer_lr/generator/generator_data.ml", import.meta.url)

const tag = new NodeProp({deserialize: value => value})
const properties = {
  closedBy: NodeProp.closedBy,
  openedBy: NodeProp.openedBy,
  group: NodeProp.group,
  isolate: NodeProp.isolate,
  tag
}
const ocamlProperties = {
  closedBy: "Node_prop.closed_by",
  openedBy: "Node_prop.opened_by",
  group: "Node_prop.group",
  isolate: "Node_prop.isolate",
  tag: "tag"
}
const warn = message => { throw new Error(message) }
const options = {
  warn,
  externalTokenizer(name, terms) {
    assert.equal(name, "ext1")
    return new ExternalTokenizer(input => {
      const term = {"{": terms.braceOpen, "}": terms.braceClose, ".": terms.Dot}[String.fromCharCode(input.next)]
      if (term !== undefined) {
        input.advance()
        input.acceptToken(term)
      }
    })
  },
  externalSpecializer(name, terms) {
    assert.equal(name, "spec1")
    return value => value === "one" ? terms.one : value === "two" ? terms.two : -1
  },
  externalProp(name) {
    assert.equal(name, "tag")
    return tag
  }
}

function fromModule(source, require = name => { throw new Error("Unexpected import: " + name) }) {
  const module = {exports: {}}
  vm.runInNewContext(source, {exports: module.exports, module, require})
  return module.exports
}

function serializedGrammar(grammar, fileName) {
  const {parser, terms} = buildParserFile(grammar, {fileName, warn, moduleStyle: "cjs", includeNames: true})
  class LocalTokenGroup {
    constructor(data, precedence, fallback) {
      Object.assign(this, {data, precedence, fallback})
    }
  }
  const imports = {
    "@lezer/lr": {LRParser: {deserialize: spec => spec}, LocalTokenGroup},
    "./external_tokens.js": {ext1: "ext1"},
    "./something": {spec1: "spec1"},
    "./script": {tag: "tag"}
  }
  // Keep the generated lookup tables alongside their JavaScript closures.
  const source = parser.replace(/get: \(value\) => (spec_\w+)\[value\] \|\| -1/g, "lookup: $1, $&")
  const {parser: spec} = fromModule(source, name => {
    assert(Object.hasOwn(imports, name), "Unmapped grammar import " + name)
    return imports[name]
  })
  assert(!spec.context && !spec.propSources, "Unmapped grammar context or prop source")
  return {spec, terms: fromModule(terms)}
}

const parseSource = ts.createSourceFile("test-parse.ts", upstreamFile("test-parse.ts"), ts.ScriptTarget.Latest, true)
const parseGrammarNames = [
  "statements", "precedence", "comments", "lookahead", "sequences",
  "contentless_repeat", "named_tops", "default_top", "blob", "nested_expression",
  "nested_outer", "script", "conditional_nesting", "incremental_nesting", "template",
  "empty_inner", "parens", "range_reuse", "offset_inner", "offset_outer",
  "nested_overlays", "phrase", "cutoff_outer"
]
const parseGrammars = []
function collectGrammars(node) {
  if (ts.isCallExpression(node) && ts.isIdentifier(node.expression) &&
      ["p", "buildParser"].includes(node.expression.text)) {
    const grammar = node.arguments[0]
    if (ts.isStringLiteral(grammar) || ts.isNoSubstitutionTemplateLiteral(grammar)) {
      const name = parseGrammarNames[parseGrammars.length]
      assert(name, "Unmapped grammar in test-parse.ts")
      const {spec, terms} = serializedGrammar(grammar.text, "test-parse.ts/" + name)
      parseGrammars.push({name, spec, terms})
    } else {
      assert(ts.isIdentifier(grammar) && grammar.text === "text", "Unmapped grammar argument")
    }
  }
  ts.forEachChild(node, collectGrammars)
}
collectGrammars(parseSource)
assert.equal(parseGrammars.length, parseGrammarNames.length)

const files = execFileSync("git", ["-C", upstream, "ls-tree", "--name-only", "HEAD:test/cases"], {encoding: "utf8"})
  .trim().split("\n").filter(file => file.endsWith(".txt")).sort()
const diagnostics = [], caseGrammars = [], examples = []
for (const file of files) {
  const source = upstreamFile("cases/" + file)
  const [, grammar] = /^([^]*?)(?:$|\n# )/.exec(source)
  const inputCases = source.slice(grammar.length)
  const name = file.slice(0, -4)
  const diagnostic = /\/\/! (.*)/.exec(grammar)?.[1].trim()
  const compile = () => buildParser(grammar, {...options, fileName: file})
  if (diagnostic) {
    assert.throws(compile, error => error.message.toLowerCase().includes(diagnostic.toLowerCase()))
    diagnostics.push([name + " fails", diagnostic])
  }
  if (!/\S/.test(inputCases)) {
    assert(diagnostic, "No input cases or diagnostic in " + file)
    continue
  }
  const parser = compile()
  const {spec, terms} = serializedGrammar(grammar, file)
  caseGrammars.push({name, spec, terms})
  for (const test of fileTests(inputCases, file)) {
    test.run(parser)
    const {strict, config, text} = test
    for (const key of Object.keys(config ?? {})) assert(["top", "dialect"].includes(key))
    const tree = parser.configure({strict, ...config}).parse(text)
    const spans = []
    tree.iterate({enter: node => { spans.push([node.name, node.from, node.to]) }})
    const nodeProps = []
    for (const type of parser.nodeSet.types) {
      for (const [key, prop] of Object.entries(properties)) {
        const value = type.prop(prop)
        if (value !== undefined) nodeProps.push([type.id, key, Array.isArray(value) ? value : [value]])
      }
    }
    examples.push({name: name + "/" + test.name, grammar: name, strict, config, text, tree, spans, nodeProps})
  }
}

function ocamlString(value) {
  const escape = char => {
    if (char === '"' || char === "\\") return "\\" + char
    if (char === "\n") return "\\n"
    if (char === "\r") return "\\r"
    if (char === "\t") return "\\t"
    const code = char.codePointAt(0)
    if (code < 32 || code === 127) return "\\" + String(code).padStart(3, "0")
    if (code >= 0xd800 && code <= 0xdfff)
      return [0xe0 | (code >> 12), 0x80 | ((code >> 6) & 63), 0x80 | (code & 63)]
        .map(byte => "\\" + byte).join("")
    return char
  }
  const lines = []
  let part = ""
  for (const char of value) {
    if (part.length >= 112) {
      lines.push(part)
      part = ""
    }
    part += !part && lines.length && char === " " ? "\\032" : escape(char)
  }
  lines.push(part)
  return '"' + lines.join("\\\n      ") + '"'
}
const seq = (values, render = String) => "[" + values.map(render).join("; ") + "]"
const pair = (key, value) => "(" + key + ", " + value + ")"
const some = value => value == null ? "None" : "Some " + ocamlString(value)
const encoded = value => "(Parse.Encoded " + ocamlString(value) + ")"
const assoc = (record, key, value) => seq(Object.entries(record), ([k, v]) => pair(key(k), value(v)))

function tokenizer(value, terms) {
  if (typeof value === "number") return "Parse.Group " + value
  if (value === "ext1")
    return "Parse.Tokenizer (brace_tokenizer ~open_:" + terms.braceOpen +
      " ~close:" + terms.braceClose + " ~dot:" + terms.Dot + ")"
  assert(value && typeof value.data === "string", "Unmapped tokenizer")
  const fallback = value.fallback === undefined ? "" : " ~else_token:" + value.fallback
  return "Parse.Tokenizer (Token.local_group" + fallback + " ~precedence:" + value.precedence +
    " " + ocamlString(value.data) + ")"
}

function specializer(value, terms) {
  if (value.lookup) {
    return "Parse.Specializer (" + value.term + ", specialize " +
      assoc(value.lookup, ocamlString, String) + ")"
  }
  assert.equal(value.external, "spec1")
  return "Parse.External_specializer (" + value.term + ", " + Boolean(value.extend) +
    ", specialize [(\"one\", " + terms.one + "); (\"two\", " + terms.two + ")])"
}

function nodeProp([position, ...entries]) {
  assert(Object.hasOwn(ocamlProperties, position), "Unmapped property " + position)
  const assignments = []
  for (let i = 0; i < entries.length; i += 2) {
    let ids = entries[i]
    if (ids < 0) {
      ids = entries.slice(i + 1, i + 1 - ids)
      i += ids.length
    } else {
      ids = [ids]
    }
    for (const id of ids) assignments.push(pair(id, ocamlString(String(entries[i + 1]))))
  }
  return "Parse.Prop (" + ocamlProperties[position] + ", [" + assignments.join("; ") + "])"
}

function printGrammar({name, spec, terms}) {
  const optional = (label, value, render) => value == null ? "" : "\n      ~" + label + ":" + render(value)
  return "  (" + ocamlString(name) + ", lazy (deserialize\n" +
    "    (Parse.spec ~version:" + spec.version +
    "\n      ~states:" + encoded(spec.states) +
    "\n      ~state_data:" + encoded(spec.stateData) +
    "\n      ~goto:" + encoded(spec.goto) +
    "\n      ~node_names:" + ocamlString(spec.nodeNames) +
    "\n      ~max_term:" + spec.maxTerm +
    "\n      ~repeat_node_count:" + spec.repeatNodeCount +
    "\n      ~token_data:" + encoded(spec.tokenData) +
    "\n      ~tokenizers:" + seq(spec.tokenizers, value => tokenizer(value, terms)) +
    "\n      ~top_rules:" + assoc(spec.topRules, ocamlString, ([state, node]) => pair(state, node)) +
    "\n      ~token_prec:" + spec.tokenPrec +
    optional("node_props", spec.nodeProps, props => seq(props, nodeProp)) +
    optional("skipped_nodes", spec.skippedNodes, seq) +
    optional("dialects", spec.dialects, value => assoc(value, ocamlString, String)) +
    optional("dynamic_precedences", spec.dynamicPrecedences, value => assoc(value, String, String)) +
    optional("specialized", spec.specialized, specs => seq(specs, value => specializer(value, terms))) +
    optional("term_names", spec.termNames, value => assoc(value, String, ocamlString)) +
    " ())));"
}

function printExample({name, grammar, strict, config, text, tree, spans, nodeProps}) {
  const triple = (a, b, c) => "(" + [a, b, c].join(", ") + ")"
  const property = ([id, key, values]) => triple(id, ocamlString(key), seq(values, ocamlString))
  const positions = spans.map(([name, from, to]) => from + "-" + to + " " + name + "\n").join("")
  return "  { name = " + ocamlString(name) + "; grammar = " + ocamlString(grammar) +
    ";\n    strict = " + strict + "; top = " + some(config?.top) + "; dialect = " + some(config?.dialect) +
    ";\n    text = " + ocamlString(text) +
    ";\n    tree = " + ocamlString(tree.toString()) +
    ";\n    spans = " + ocamlString(positions) +
    ";\n    properties = " + seq(nodeProps, property) + " };"
}

writeFileSync(output,
  "(* Generated by tooling/lezer_lr/generator/generate.mjs. *)\n" +
  "(* Test data from @lezer/generator under MIT, copyright (C) 2018 Marijn Haverbeke and others. *)\n" +
  "open Lezer_common\nopen Lezer_lr\nopen Generator_support\n\n" +
  "let grammars : (string * unit Parse.t Lazy.t) list = [\n" +
  [...parseGrammars, ...caseGrammars].map(printGrammar).join("\n") + "\n]\n\n" +
  "let examples : example list = [\n" + examples.map(printExample).join("\n") + "\n]\n")
console.log(examples.length + " runtime examples, " + caseGrammars.length + " runnable grammar files, " +
  diagnostics.length + " generator-only diagnostics:\n" +
  diagnostics.map(([name, message]) => "- " + name + " (" + message + ")").join("\n"))
