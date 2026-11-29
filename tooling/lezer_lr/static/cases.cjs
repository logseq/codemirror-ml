// Validity is checked against both the reference error nodes and strict mode.
module.exports = {
  "codemirror/lang-wast/wast.lr.json": [
    {name: "empty module", doc: "", valid: true},
    {
      name: "nested forms, skipped comments, and a non-BMP string",
      doc: '(module\n  ;; arithmetic\n  (func $add (param i32) (result f64)\n    (f64.const -0x1.fp2) (; skipped ;))\n  (data "💡"))',
      valid: true,
    },
    {name: "missing delimiters at EOF", doc: "(module (func (param i32)", valid: false},
    {name: "delete an unmatched closer", doc: "(module ) ) (func)", valid: false},
    {
      name: "replace a specialized type with a numeric literal",
      doc: "(module (func (param i32)) (data \"💡\") (func (result i64)) (func (param f32)))",
      valid: true,
      edit: {old: "i64", replacement: "42.5"},
    },
  ],
  "codemirror/lang-vue/vue.lr.json": [
    {
      name: "local text, entities, and adjacent interpolation delimiters",
      doc: "Olá 💡 &amp; {{ user.name }}{{}}!",
      valid: true,
    },
    {name: "missing closing interpolation delimiter", doc: "💡{{ user.name", valid: false},
    {
      name: "directive attribute top rule",
      top: "Attribute",
      doc: 'v-bind:class.camel="state.active + 1"',
      valid: true,
    },
    {
      name: "plain attribute with entity and alternate quote local group",
      top: "Attribute",
      doc: "title='💡 &amp; text'",
      valid: true,
    },
    {
      name: "incomplete script attribute",
      top: "Attribute",
      doc: '@click="invoke()',
      valid: false,
    },
  ],
  "codemirror/lang-yaml/frontmatter.lr.json": [
    {
      name: "frontmatter with a CRLF and a non-BMP value",
      doc: "---\r\ntitle: 💡\r\n---\r\n# Heading\n",
      valid: true,
    },
    {name: "closing delimiter at EOF", doc: "---\nname: sample\n---", valid: true},
    {name: "unterminated frontmatter candidate", doc: "---\nname: sample\n", valid: false},
    {name: "delimiter inside ordinary body text", doc: "paragraph\n---\nlast", valid: true},
  ],
  "lezer/json/json.lr.json": [
    {
      name: "nested objects and arrays, escapes, and non-BMP offsets",
      doc: '{"💡": [null, -12.5e+2, false, {"name": "\\"quoted\\""}], "other": true}',
      valid: true,
    },
    {name: "missing value between commas", doc: '{"💡": [1,,2], "tail": null}', valid: false},
    {name: "mismatched closer and trailing data", doc: '[{"a": 1] x', valid: false},
    {name: "unexpected EOF in nested value", doc: '{"emoji": ["💡", true', valid: false},
    {
      name: "replace a numeric array member with a nested object",
      doc: '[{"a": [2, 3]}, {"💡": null}, 1234567, {"b": [4, 5]}, {"c": [6, 7]}]',
      valid: true,
      edit: {old: "1234567", replacement: '{"edit": [false, 0]}'},
    },
  ],
  "lezer/java/java.lr.json": [
    {
      name: "method declaration and contextual method call",
      doc: "class Main { int f() { return g(); } }",
      valid: true,
    },
    {name: "missing field initializer", doc: "class Main { int n = ; }", valid: false},
  ],
  "lezer/lezer/lezer.lr.json": [
    {
      name: "top rule and contextual token declaration",
      doc: "@top Test { word+ }\n@tokens { word { $[a-z]+ } }",
      valid: true,
    },
    {name: "missing rule closer", doc: '@top Test { "x"', valid: false},
  ],
};
