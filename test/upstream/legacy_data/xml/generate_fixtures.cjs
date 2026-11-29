/* Upstream oracle for @codemirror/legacy-modes 6.5.5 and streamparser 6.0.0. */
const {deepEqual, equal} = require("node:assert/strict")
const {html, mkXML, xml} = require("@codemirror/legacy-modes/mode/xml")
const {StringStream} = require("@codemirror/streamparser")

const custom = mkXML({
  allowMissingTagName: true,
  alignCDATA: true,
  matchClosing: false,
  multilineTagIndentPastTag: false,
  multilineTagIndentFactor: 3,
})
const overrideHtml = mkXML({
  htmlMode: true,
  autoSelfClosers: {void: true},
  implicitlyClosed: {open: true},
  contextGrabbers: {"ος": {"i\u0307": true}, open: {void: true}},
  doNotIndent: {QUIET: true},
  allowUnquoted: false,
  allowMissing: false,
  caseFold: false,
  multilineTagIndentPastTag: false,
  multilineTagIndentFactor: 0,
})

// A line entry is [source, additional indentation probes, skipAttribute offset].
const scenarios = [
  ["Xml", xml, "text, entities and UTF-16 names", [
    [" hi  &ok.ns:x-1; &#42; &#xAf; &#XFF; &#; &; &bad 😀<😀𝄞/> after"],
    ["<\uD800 x='v'"],
    ["\t>", ["</\uD800>", "</>", "  </\uD800>"]],
    ["</\uD800>"],
  ]],
  ["Xml", xml, "declarations and multiline blocks", [
    ["<?xml version='1.0'", ["", "?>"]],
    ["   ?> <!doctype.example x [<!ELEMENT x (<y>)>", [""]],
    ["]><x><!-- comment & < > ", [""]],
    ["    %--> <![CDATA[&raw", [""]],
    ["  ]]> <!-x> <![Unknown[ hello <z/> </x>"],
    ["<?p?><?unfinished", [""]],
    ["", [""]],
    ["\t data?>"],
  ]],
  ["Xml", xml, "attributes, tab columns and injected values", [
    ["\t<r bare = unquoted q='' eq='value' x=", ["", "/>", "</r>"]],
    ["  missing='text", ["", ">", "</r>"], 0],
    ["", ["", "</r>"]],
    ["\tcontinued' a='again'/>"],
    ["x <inline q=\"one", ["", "<c>"]],
    ["   two\" >", ["", "</inline>"]],
    ["<injected v="],
    [">", ["</injected>"], 0],
    ["</injected>"],
  ]],
  ["Xml", xml, "recovery and trailing slash words", [
    ['< > <broken a="x"<lost <valid a/b//>'],
    ["<t/////> <t//z x/=/p /> <t//// y=1>"],
    ["  </bad extra/> <a <&amp; <!x>"],
    ["<x a <</x> <t a=<b/>"],
    ["<x a=<!-- hello --> <y/>"],
    ["<z a=<!--bad <w/>"],
    ["<> </> <a b=> <a ==\"x\">"],
  ]],
  ["Xml", xml, "context indentation and mismatched closing tags", [
    ["<root>", ["<x>", "</root>", "</Root>", " </root>"]],
    ["\t<a><b>", ["text", "</a>", "</b>", "</root>"]],
    ["text <inline>", ["text", "</inline>"]],
    ["\t</inline></bad>", ["", "</a>", "</root>"]],
    ["</a>"],
    ["</root>"],
    ["<root></><next>"],
  ]],
  ["Html", html, "HTML empty tags and optional closes", [
    ["<DIV><IMG SRC=x disabled><br/>"],
    ["  <ul>", ["</ul>"]],
    ["    <LI class = one checked>", ["<li>", "</ul>", "</LI>", "</li>"]],
    ["    <li><li/>", ["</ul>", "</LI>"]],
    ["  </ul><ul><li /></ul>"],
    ["  <p><span><em>t</em></span>", ["<p>", "<hr>", "</DIV>"]],
    ["  <hr><table><thead><tr><td>x", ["<td>", "<tr>", "</table>"]],
    ["  <th>y</th><td>z</tr><tbody><tr><td>", ["<th>", "</tr>", "</table>"]],
    ["  </tr></tbody></table>"],
    ["</div>"],
  ]],
  ["Html", html, "HTML suppressed indentation and case", [
    ["<pre><code q='one", ["", "</pre>"]],
    [" two'>", ["", "</code>", "</pre>"]],
    ["     <x/>", ["<x>", "</code>"]],
    ["</code></pre>"],
    ["<PRE>", ["", "</PRE>", "</pre>"]],
    ["</PRE><script>1 < 2 </script>"],
    ["<constructor>", ["<name>", "<constructor>", "<prototype>"]],
    ["</constructor><__proto__>", ["<constructor>", "<normal>"]],
    ["</__proto__>"],
  ]],
  ["Custom", custom, "presence and alignment overrides", [
    ["<>", ["", "</>", "<![CDATA[", "x <![CDATA[ y"]],
    ["</>", ["", "</>"]],
    ["\t<item", ["", "/>"]],
    ["\t q=\"one", ["", "q"]],
    ["\t more\"", [""]],
    ["></other>", [""]],
    ["<no/><x> <q/>", ["<![CDATA[", "x<![CDATA[", "x<![cdata["]],
  ]],
  ["Override_html", overrideHtml, "replace HTML tables and use Unicode lowercase", [
    ["<BR>"],
    ["</BR><QUIET>", ["", "<x>"]],
    ["</QUIET><quiet>", ["", "<x>"]],
    ["</quiet><OPEN>", ["<VOID>", "</different>"]],
    ["<VOID><o id=unquoted bare>", ["", "</o>"]],
    ["</o><ΟΣ>", ["<İ>", "</ΟΣ>"]],
    ["<İ attr", ["", "/>"]],
    ["/>", ["", "</ΟΣ>"]],
  ]],
]

function quoted(str) {
  return '"' + Array.from(str, (ch) => {
    if (ch === "\\" || ch === '"') return "\\" + ch
    const code = ch.charCodeAt(0)
    return code < 32 || code === 127 ? "\\" + String(code).padStart(3, "0") : ch
  }).join("") + '"'
}
function text(str) {
  if (!str.isWellFormed()) {
    const units = str.split("").map(ch => "0x" + ch.charCodeAt(0).toString(16))
    return "units [|" + units.join("; ") + "|]"
  }
  return "text " + quoted(str)
}
const optional = (value, print) => value == null ? "None" : "Some (" + print(value) + ")"
const list = values => "[ " + values.join("; ") + " ]"

function runLine(mode, state, source, skip) {
  const stream = new StringStream(source, 4, 2)
  const tokens = []
  if (!source) mode.blankLine?.(state, 2)
  while (!stream.eol()) {
    stream.start = stream.pos
    if (stream.pos === skip) mode.skipAttribute(state)
    const style = mode.token(stream, state)
    if (stream.pos <= stream.start) throw new Error("tokenizer failed to advance")
    tokens.push([stream.pos, style, mode.xmlCurrentTag(state)])
  }
  return tokens
}

console.log("(* Generated by generate_fixtures.cjs from the pinned upstream packages. *)")
console.log("module Text = Codemirror_ml_legacy_modes.Mode.Text\n")
console.log("let text input = Result.get_ok (Text.of_utf8 input)")
console.log("let units input = Result.get_ok (Text.of_code_units input)\n")
console.log("type preset = Xml | Html | Custom | Override_html\n")
console.log("let scenarios = [")
for (const [preset, mode, label, lines] of scenarios) {
  equal(mode.name, "xml")
  equal(mode.configuration, ["Html", "Override_html"].includes(preset) ? "html" : "xml")
  console.log("  (" + preset + ", " + quoted(label) + ", [")
  const state = mode.startState(7)
  for (const [source, extra = [], skip] of lines) {
    const indent = mode.indent(state, source, {unit: 2})
    const snapshot = (mode.copyState || (state => ({...state})))(state)
    const contextBefore = mode.xmlCurrentContext(snapshot)
    const tokens = runLine(mode, state, source, skip)
    deepEqual(mode.xmlCurrentContext(snapshot), contextBefore)
    equal(mode.indent(snapshot, source, {unit: 2}), indent)
    deepEqual(runLine(mode, snapshot, source, skip), tokens)
    const tokensMl = tokens.map(([stop, style, tag]) => {
      const tagMl = optional(tag, ({name, close}) => text(name) + ", " + close)
      return "(" + stop + ", " + optional(style, quoted) + ", " + tagMl + ")"
    })
    const probes = extra.map(after =>
      "(" + text(after) + ", " + optional(mode.indent(state, after, {unit: 2}), String) + ")")
    console.log("    (" + [text(source), optional(skip, String), optional(indent, String),
      list(tokensMl), list(probes), list(mode.xmlCurrentContext(state).map(text))].join(", ") + ");")
  }
  console.log("  ]);")
}
console.log("]\n")

const {indentOnInput, commentTokens} = xml.languageData
const {open, close} = commentTokens.block
console.log("let comment_delimiters = " + quoted(open) + ", " + quoted(close))
const electricInputs = ["</a>", " </ns:p>", "x</\tnode >", "</>", "</ >", "</é>", "</x-y>",
  "</x> ", "</x>\n", "</x\n>", "</a><b>"]
console.log("let indent_on_input = " + list(electricInputs.map(source =>
  "(" + text(source) + ", " + indentOnInput.test(source) + ")")))
