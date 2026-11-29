// Generate the OCaml fixture using the published, pinned CodeMirror modes.
// Pass the directory containing the pinned npm installation as argv[2].
import {readFileSync} from "node:fs"
import {createRequire} from "node:module"
import {resolve} from "node:path"

const require = createRequire(resolve(process.argv[2], "package.json"))
for (const [pkg, version] of [
  ["@codemirror/language", "6.13.1"],
  ["@codemirror/legacy-modes", "6.5.5"]
]) {
  const manifest = JSON.parse(readFileSync(resolve(process.argv[2], "node_modules", pkg, "package.json")))
  if (manifest.version !== version) throw new Error(`Expected ${pkg}@${version}`)
}
const {StringStream} = require("@codemirror/language")
const {pug} = require("@codemirror/legacy-modes/mode/pug")
if (Object.keys(pug).sort().join(",") !== "copyState,startState,token") {
  throw new Error("Unexpected Pug callbacks or metadata")
}

const documents = [
  ["tags and literals", [
    "doctype html", "doctypeX", "doctype", "html", "\tbody#app.main[data]",
    "  custom-element: svg:foreignObject/", "figure: img/", "tag--: ",
    "p Hello #{notInterpolated}", "p | Still text #{x}", "| line #{x}",
    "|", "  .", "    hello", "  <em>raw</em>", "    .still-pug",
    "a-b:", "p#\ud83d\ude00", "p#\ud800", "| \ud800 😀", "p\u00a0x",
    "DOCTYPE html", "p ! foo", ": markdown", ".class-1", "#_id-2"
  ]],
  ["directives and indentation", [
    "yield", "yielding", "extends ./layout", "extend base", "block prepend scripts",
    "block append scripts", "block  content", "block", "p",
    "append body", "prepend head", "include:markdown-it README.md", "include ./file",
    "include", "p", ":markdown-it", "  p still a tag", "// comment",
    "\t//- hidden", "\t\tp not an indented comment", "- const x = 0", "= x", "!= x",
    "mixin message(x)", "while x > 0", "if x", "unless false", "else if ready", "else",
    "case thing", "  when 1: p one", "  when {a: 1}: p object", "  default: p none",
    "ifx", "-   each a, i in values", "for item in thing", "each nope", "p",
    "each", "p", "each a  in values", "each a\tin values"
  ]],
  ["delegation and retries", [
    "#{name}", "#{ {answer: 42}.answer }", "#{call('}')}", "#{", "",
    "{a: 1}", "}", "+name(a, fn(2))(title='t')", "+name(title='t')", "+name()",
    "+name", "+#{which}(value)", "+#{which}(foo='bar')", "+#{which} next",
    "div&attributes(obj)", "div&attributes", "div&attributesx",
    "p!= <span", "p= '😀'", "- /* open", "p", "- close */ encoded"
  ]],
  ["attribute expressions", [
    "input(disabled checked)", "p(a b, c)", "p(title='hi' id=\"x\")",
    "p( title = 'a', data-id != value, class=names selected=true )",
    "p(a=1 + 2 b=3)", "p(a=!condition b=0)", "p(a=typeof x b=0)",
    "p(a=(first && second) b=2)", "p(a=fn([a, b], {k: 2}) b=3)",
    "p(a=[1,, 3] b={...obj, k: 1} c=/x+/g d=`hi` e)",
    "p(a=x?.y b=x?.[key] c=x?.(key) d=x ?? fallback z)",
    "p(a=() => 1 b=(x) => x + 1 c=function () { return 1 } d)",
    "p(a=new Date() b=class {} c=async x => x d=x instanceof Thing e)",
    "p(a=left ? middle : right b=0)", "p(a=left ? middle other=value)",
    "p(a=x ? 1 : () => {} b=1)", "p(a=`before ${foo} after` b=1)",
    "p(disabled, checked=true id=x)", "p(a! = true id=x)",
    "p(a=x; var y=1 b=2)", "p(a=super b=2)",
    "p(a=x => y => y b=1)", "p(a=function* f() {} b=1)",
    "p(a=class extends base.Nested {} b=1)", "p(a=({a() {}, get b() {}}) b=1)",
    "p(a=x &&= y b=1)", "p(a=x **= y b=1)", "p(a=import('m') b=1)",
    "p(a=new.target b=1)", "p(a=foo(,x) b=1)", "p(a=1__2 b=1)",
    "p(a=left /* comment */ b=right)", "p(a=x /*", " comment */ b=y)",
    "p(a=", "", "  [1, {b: 2}]", "  b='end')", "script(type=\"text/plain\").",
    "  p still a tag", "p(a='bad b=0)", "p", "x='done' y=3)"
  ]]
]

const forks = [
  ["attribute nesting", ["p(id=[", "{key: 2}"], ["  ] title='hi')", "p"], ["  3] class='c')", "p"]],
  ["interpolation and JavaScript comment", ["#{ {key: /* comment"], ["  */ 1} }"], ["still comment", "  */ true} }"]],
  ["dynamic mixin continuation", ["+#{selected}"], ["(a)"], ["(a)"]],
  ["pending rest of line", ["include"], ["p"], ["div"]]
]

function tokenize(lines, state) {
  return lines.map(line => {
    const stream = new StringStream(line, 4, 2)
    const tokens = []
    for (let retries = 0; !stream.eol();) {
      stream.start = stream.pos
      const style = pug.token(stream, state) ?? null
      tokens.push([stream.start, stream.pos, style])
      retries = stream.pos > stream.start ? 0 : retries + 1
      if (retries === 10) throw new Error(`No progress in ${JSON.stringify(line)}`)
    }
    return [line, tokens]
  })
}

function ocamlString(value) {
  return '"' + [...Buffer.from(value)].map(byte => {
    if (byte === 34 || byte === 92) return "\\" + String.fromCharCode(byte)
    if (byte >= 32 && byte < 127) return String.fromCharCode(byte)
    return "\\" + String(byte).padStart(3, "0")
  }).join("") + '"'
}

function text(value) {
  if (value.isWellFormed()) return `text ${ocamlString(value)}`
  const units = Array.from({length: value.length}, (_, i) => value.charCodeAt(i))
  return `units [| ${units.join("; ")} |]`
}

function renderLines(lines) {
  return `[\n${lines.map(([line, tokens]) => {
    const spans = tokens.map(([from, to, style]) =>
      `(${from}, ${to}, ${style === null ? "None" : "Some " + ocamlString(style)})`)
    return `    (${text(line)}, [${spans.join("; ")}]);`
  }).join("\n")}\n  ]`
}

console.log(`(* Generated from the pinned CodeMirror oracle by generate_fixtures.mjs. *)
let text = Codemirror_ml_legacy_modes.Mode.text
let units values =
  match Codemirror_ml_legacy_modes.Mode.Text.of_code_units values with
  | Ok slice -> slice
  | Error _ -> invalid_arg "fixture code units"

let documents = [`)
for (const [name, lines] of documents) {
  console.log(`  (${ocamlString(name)}, ${renderLines(tokenize(lines, pug.startState(2)))});`)
}
console.log("]\n\nlet forks = [")
for (const [name, pre, a, b] of forks) {
  const original = pug.startState(2)
  const prefix = tokenize(pre, original)
  const copy = pug.copyState(original)
  console.log(`  (${ocamlString(name)}, ${renderLines(prefix)}, ${renderLines(tokenize(a, original))}, ${renderLines(tokenize(b, copy))});`)
}
console.log("]")
