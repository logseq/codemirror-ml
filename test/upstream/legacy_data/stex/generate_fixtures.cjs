// Install @codemirror/legacy-modes@6.5.5 and @codemirror/language@6.13.1
// into a scratch npm prefix and add its node_modules directory to NODE_PATH.
// Run this script and format the output with ocamlformat to regenerate
// stex_fixtures.ml. No npm packages are needed to run the Dune tests.
const assert = require("node:assert/strict");
const { StringStream } = require("@codemirror/language");
const { stex, stexMath } = require("@codemirror/legacy-modes/mode/stex");

const line = (text, state = 0) => ["Line", state, text];
const token = (text, start, pos, state = 0) => ["Token", state, text, start, pos];
const blank = (state = 0) => ["Blank", state];
const copy = (target, source = 0) => ["Copy", source, target];
const indent = (text, state = 0) => ["Indent", state, text];

const cases = [
  ["normal words, digits, and comment precedence", "Text", [
    line("first_word and-other +name 12.5%3; % trailing"),
    line("with\ttabs\u00a0and unicode: 野😃"),
    line("0_x A2.2 3% trailing"),
    line("} ] ) )word (word [plain] [another]"),
  ]],
  ["command and escape ranges", "Text", [
    line(String.raw`\$ \& \% \# \{ \} \_ \, \; \! \/ \\ \* \: \? \1`),
    line("\\@\u00bf \\À\u1fff\u2060\uffff \\漢😃 \\x\u2000 \\x\u205f \\x\u2060"),
    line("\\x\ud800 \\x\udc00 \\é"),
    line(String.raw`\constructor{x} \toString{x} \DEFAULT{x} \usepackageSuffix{x}`),
    line(String.raw`\usepackage` + " \t\r[option]{package}"),
  ]],
  ["named commands and successive arguments", "Text", [
    line(String.raw`\documentclass[11pt,a4paper]{article}{extra}`),
    line(String.raw`\documentclass{article}`),
    line(String.raw`\importmodule{file-name}{Module.Name}[extra]`),
    line(String.raw`\usepackage{pkg} \begin{align*} x \end{align*}`),
    line(String.raw`\label{a} \ref{b} \eqref{c} \cite{d}`),
    line(String.raw`\bibitem{e} \Bibitem{f} \RBibitem{g} \bibItem{h}`),
  ]],
  ["nested command precedence and mismatched closers", "Text", [
    line(String.raw`\importmodule{top {deep {deeper}} after \unknown{inside} outer]`),
    line(String.raw`\label{first \documentclass[inner]{second} outer}`),
    line(String.raw`\usepackage{before \ref{inner}[extra]}]`),
    line(String.raw`\label`),
    line(" \t"),
    line("[after]{extra}"),
    blank(),
    line("] }"),
  ]],
  ["all math delimiters and inline return", "Text", [
    line(String.raw`$x$ $$y$z$$ \[a\] \(b\) tail`),
    line(String.raw`\label{$x$ immediate}[extra]`),
    line(String.raw`$x\$\$ \( \]$ normal`),
    line(String.raw`$$a$ b`),
    line(String.raw`c$$ tail \[x`),
    line(String.raw`y\] \(`),
    line(String.raw`z\) text $math`),
    indent("  }"),
    blank(),
    line("text ]"),
  ]],
  ["math token classes and whitespace", "Math", [
    line("aBC xyz_abc @ \\Command \\a@B \\é 😃"),
    line("\ud800 \udc00"),
    line("1 2. .3 4.5 4..5 ...6 1e3 6.7.8"),
    line(String.raw`\$ \& \% \# \{ \} \_ \, \; \! \/ \\ \* \$`),
    line("^_&  +-<>|=,/@!*:;'\"\u0060~#? {}[]() ? $ \u00a0\u2028\u2029\ufeff\t\r  variable % comment"),
    line("after_comment"),
    blank(),
    line(String.raw`outside \[inside\] outside`),
  ]],
  ["copy shares argument counters but keeps the stack and phase independent", "Text", [
    line(String.raw`\importmodule{first}`),
    copy(1),
    line("[second]"),
    line("{third}", 1),
    blank(),
    line("]"),
    line("] [fourth]", 1),
    blank(1),
    line(String.raw`\documentclass[`),
    copy(1),
    line("]{article}"),
    line("book", 1),
    blank(),
    line("]", 1),
  ]],
  ["copy preserves the current math delimiter", "Text", [
    line(String.raw`\[start`),
    copy(1),
    line(String.raw`finish\] next`),
    line(String.raw`finish\) still\] next`, 1),
    line(String.raw`\(restart`),
    copy(2),
    blank(),
    line("plain ]"),
    line(String.raw`finish\) plain`, 2),
  ]],
  ["copy preserves permanent math mode and blank-line reset is local", "Math", [
    copy(1),
    blank(),
    line("abc $x$"),
    line("abc $x$", 1),
    indent("  {", 1),
  ]],
  ["unusual token starts and calls at end of line", "Text", [
    token(String.raw`prefix\usepackage`, 0, 6),
    line("{default}"),
    token(String.raw`prefix\usepackage`, 6, 6),
    line("{named"),
    token("", 0, 0),
    indent("    "),
    token("}", 0, 0),
    token("", 0, 0),
    line("]"),
  ]],
];

const quote = (str) => '"' + str
  .replace(/[\\"\x00-\x1f\x7f]/g, c => ({
    "\\": "\\\\", '"': '\\"', "\n": "\\n", "\r": "\\r", "\t": "\\t",
  })[c] ?? "\\" + String(c.charCodeAt(0)).padStart(3, "0")) + '"';
const input = str => str.isWellFormed()
  ? "Utf8 " + quote(str)
  : "Units [| " + str.split("").map(c => "0x" + c.charCodeAt(0).toString(16)).join("; ") + " |]";
const style = str => str == null ? "None" : "Some " + quote(str);
const pair = ([pos, tokenStyle]) => pos + ", " + style(tokenStyle);
const modes = { Text: stex, Math: stexMath };
const readToken = (mode, stream, state) => {
  const tokenStyle = mode.token(stream, state);
  return [stream.pos, tokenStyle];
};

function contract(mode) {
  assert.deepEqual(Object.keys(mode.languageData), ["commentTokens"]);
  assert.deepEqual(Object.keys(mode.languageData.commentTokens), ["line"]);
  assert.equal(mode.electricInput, undefined);
  assert.equal(mode.languageData.indentOnInput, undefined);
  return [mode.name, mode.languageData.commentTokens.line, mode.mergeTokens !== false];
}

for (const mode of Object.values(modes)) {
  assert.equal(mode.indent, undefined);
  assert.deepEqual(contract(mode), contract(stex));
}
const [modeName, lineComment, mergeTokens] = contract(stex);
console.log(`(* Generated by generate_fixtures.cjs using @codemirror/legacy-modes 6.5.5
   at cee55a6909d5497a48960d19ed7d53ce8e5d59a7. *)

type mode = Text | Math
type input = Utf8 of string | Units of int array
type token = int * string option

type step =
  | Line of int * input * token list
  | Token of int * input * int * int * token
  | Blank of int
  | Copy of int * int
  | Indent of int * input * int option
`);
console.log("let name = " + quote(modeName));
console.log("let line_comment = " + quote(lineComment));
console.log("let merge_tokens = " + mergeTokens);
console.log("\nlet cases = [");
for (const [name, parser, steps] of cases) {
  const mode = modes[parser];
  const states = new Map([[0, mode.startState(2)]]);
  console.log("  (" + quote(name) + ", " + parser + ", [");
  for (const [operation, id, data, start, pos] of steps) {
    const state = states.get(id);
    if (!state) throw new Error("Unknown state " + id);
    switch (operation) {
      case "Blank":
        mode.blankLine(state, 2);
        console.log("    Blank " + id + ";");
        break;
      case "Copy":
        states.set(data, mode.copyState(state));
        console.log("    Copy (" + id + ", " + data + ");");
        break;
      case "Indent": {
        const value = mode.indent?.(state, data, 2);
        console.log("    Indent (" + id + ", " + input(data) + ", " +
          (value == null ? "None" : "Some " + value) + ");");
        break;
      }
      case "Line":
      case "Token": {
        const stream = new StringStream(data, 4, 2);
        if (operation === "Token") {
          stream.start = start;
          stream.pos = pos;
          const value = readToken(mode, stream, state);
          console.log("    Token (" + [id, input(data), start, pos].join(", ") +
            ", (" + pair(value) + "));");
          break;
        }
        const tokens = [];
        while (!stream.eol()) {
          stream.start = stream.pos;
          const value = readToken(mode, stream, state);
          assert.ok(value[0] > stream.start);
          tokens.push("(" + pair(value) + ")");
        }
        console.log("    Line (" + id + ", " + input(data) + ", [" + tokens.join("; ") + "]);");
        break;
      }
      default:
        throw new Error("Unknown fixture step " + operation);
    }
  }
  console.log("  ]);");
}
console.log("]");
