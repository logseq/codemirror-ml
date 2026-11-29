// Capture observable traces using the pinned CodeMirror packages. See README.md.
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";

const require = createRequire(import.meta.url);
const sourcePath = require.resolve("@codemirror/legacy-modes/mode/gherkin");
const streamPath = require.resolve("@codemirror/streamparser");
for (const [path, version] of [[sourcePath, "6.5.5"], [streamPath, "6.0.0"]]) {
  const manifest = JSON.parse(readFileSync(join(dirname(path), "../package.json")));
  if (manifest.version !== version) {
    throw new Error("Expected " + manifest.name + "@" + version);
  }
}
const { gherkin } = require(sourcePath);
const { StringStream } = require(streamPath);

const feature = "Feature: sample";
const scenario = "Scenario: sample";
const step = "Given a sample";
const payload = "payload";
const traces = [
  ["heading permissions and repeated features", [
    "Background: too early",
    "Scenario: too early",
    "Examples: too early",
    "Given too early",
    "Feature: first",
    "Given too early",
    "Scenario Outline: <title>",
    "Background: now allowed <literal>",
    "Background: cannot repeat",
    "Scenario: reset <literal>",
    "Scenario Outline: <placeholders again>",
    "Background: disallowed after outline",
    "Feature: again",
    "Background: allowed again",
    "Feature: yet again",
    "Examples: no longer allows background",
    "Background: disallowed after examples",
    "Feature: final feature",
    "Scenario: disallows background",
    "Background: disallowed after scenario",
  ]],
  ["keyword priority and same-line exceptions", [
    "@first\t@second # Feature: comment",
    "@ # comment",
    " @first Feature: Examples: @suppressed \"string\"",
    "Examples: Examples: @tag Scenario: <disabled>",
    "Given Examples: <disabled> # comment",
    "Then <place> <unterminated",
    "Feature: Scenario: <plain>",
    " Scenario: trailing",
    "When Feature: <now a step parameter>",
    "@tag Background: trailing",
    "scenario: case-sensitive",
    "Scenario : intervening space",
    "Given\twrong delimiter",
    "Given",
    " Given  two spaces",
    "Gegeben seien mehr",
    "Gegeben sei mehr",
    "* bullet",
    "Given\u00a0nonbreaking-space",
    "前提条件を満たす",
    "Narrative @tag Scenario: after the tag",
    "One wordThen Given is still narrative",
  ]],
  ["table header, body, and boundary resets", [
    feature, scenario, " | a table cannot start yet |", step,
    "\t| first | second |",
    "",
    "\u00a0| \t|body @tag # ordinary table content| \t",
    " | a \\| b |",
    " \t",
    " | a table cannot restart |",
    "Examples: | one | two |",
    " |three| four|",
    "@end",
    " | cannot restart |",
    step,
    " | new header |",
    "not a row | plain |",
    " | still plain |",
  ]],
  ["doc strings, inline delimiters, and dangling input", [
    feature, "Scenario Outline: <placeholder>", " \"\"\"not yet a doc string",
    step, "   \"\"\"open\"\"\"", "", " \t",
    "body | cell\u2028# string\u2029tail",
    "  \"\"\" <still-enabled> | not a table | # comment",
    "  \"unclosed # string <not a placeholder>",
    "\"backslash\\\"after \"unclosed",
    "<open # parameter and > \"string\" # comment",
    "Then next",
    "\"\"\"   \"\"\" # back on the same line",
    "\"\"\" only inline",
    "Examples: <disabled>",
    "\"\"\"",
    "@inside # string",
    "\"\"\"tail",
    "<still disabled>",
  ]],
  ["UTF-16 boundaries and ECMAScript whitespace", [
    "\uFEFF@🦖\u202F@é\u0085x # 🐾\u2028@tail",
    [0x40, 0xd800, 0xd83d, 0xde00, 0x20, 0x22, 0xdc00, 0x22, 0x23, 0xdfff],
    feature, scenario, step,
    [0x3c, 0xd800, 0x3e, 0x3c, 0xdfff, 0x20, 0xd83d, 0xde00],
    "\u0085Given non-whitespace prefix",
    "Given ab#c\rd\u2029e",
    "\"a\u2028b\"",
    "<a\u2029b>",
    "  ",
  ]],
];
const copies = [
  ["copy an open doc string", [feature, scenario, step, '"""'], [
    '""" done <still enabled>',
    " | unavailable |",
  ], [
    "still a string | cell",
    '"""',
    "@resume",
  ]],
  ["copy an open table", [feature, scenario, step, "| header |"], [
    "Scenario: fork starts another scenario",
    " | unavailable |",
    "@resume",
  ], [
    "",
    "\t| body |",
    "Given leave the table",
    " | new header |",
  ]],
  ["copy outline permissions", [feature, "Scenario Outline: outline"], [
    "Scenario: changes permissions",
    "Background: disallowed",
    "<disabled>",
  ], [
    "<enabled>",
    "Background: still allowed",
    "Given the background step",
    "<enabled after step>",
  ]],
];

function tokenSpans(state, input) {
  const line = typeof input === "string" ? input : String.fromCharCode(...input);
  const stream = new StringStream(line, 4, 2);
  const spans = [];
  if (line.length === 0) gherkin.blankLine?.(state, 2);
  while (!stream.eol()) {
    const from = stream.pos;
    stream.start = from;
    const style = gherkin.token(stream, state);
    if (stream.pos <= from) throw new Error("Token failed to advance in " + line);
    spans.push([from, stream.pos, style ?? ""]);
  }
  return spans;
}

const string = JSON.stringify;
function traceRows(state, lines) {
  return lines.map(line => {
    const input = typeof line === "string"
      ? "Text " + string(line)
      : "Units [| " + line.map(unit => "0x" + unit.toString(16)).join("; ") + " |]";
    const spans = tokenSpans(state, line).map(
      ([from, to, style]) => "(" + [from, to, string(style)].join(", ") + ")"
    );
    return "(" + input + ", [ " + spans.join("; ") + " ]);";
  }).join("\n");
}

const rules = [
  ["feature", []],
  ["background", [feature]],
  ["outline", [feature]],
  ["examples", [feature]],
  ["scenario", [feature]],
  ["step", [feature, scenario]],
];
const source = readFileSync(sourcePath, "utf8");
const patterns = [...source.matchAll(/stream\.match\(\/\((.*?)\)(:)?\/\)/gu)];
if (patterns.length !== rules.length) throw new Error("Unexpected keyword rules");
if (gherkin.name !== "gherkin" ||
    ["blankLine", "indent", "languageData", "mergeTokens", "copyState",
     "electricChars", "electricInput"].some(key => Object.hasOwn(gherkin, key))) {
  throw new Error("Unexpected mode default");
}

console.log("(* Generated by capture_reference.mjs from Legacy Modes 6.5.5. *)");
console.log("type input = Text of string | Units of int array");
console.log("let payload = " + string(payload));
console.log("let keywords = [");
for (const [index, [name, setup]] of rules.entries()) {
  const [, alternatives, suffix = ""] = patterns[index];
  console.log("(" + string(name) + ", [ " + setup.map(string).join("; ") + " ], [");
  for (const alternative of alternatives.split("|")) {
    const keyword = alternative.replace(/\\([-*])/gu, "$1") + suffix;
    const state = gherkin.startState(2);
    for (const line of setup) tokenSpans(state, line);
    const spans = tokenSpans(state, keyword + payload);
    const width = spans[0]?.[1];
    const expectedShape = [[0, width, "keyword"], [width, keyword.length + payload.length, ""]];
    if (string(spans) !== string(expectedShape)) {
      throw new Error("Unexpected keyword trace for " + keyword + ": " + string(spans));
    }
    console.log("(" + string(keyword) + ", " + width + ");");
  }
  console.log("]);");
}
console.log("]");
console.log("let traces = [");
for (const [name, lines] of traces) {
  console.log("(" + string(name) + ", [");
  console.log(traceRows(gherkin.startState(2), lines));
  console.log("]);");
}
console.log("]");
console.log("let copies = [");
for (const [name, setup, left, right] of copies) {
  const state = gherkin.startState(2);
  console.log("(" + string(name) + ", [");
  console.log(traceRows(state, setup));
  console.log("], [");
  console.log(traceRows({ ...state }, left));
  console.log("], [");
  console.log(traceRows({ ...state }, right));
  console.log("]);");
}
console.log("]");
