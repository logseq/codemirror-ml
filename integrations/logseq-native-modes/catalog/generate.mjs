// Generate mode_data.ml from the MIT-licensed CodeMirror 5 mode metadata.
// Pass the CodeMirror 5.65.18 directory and Logseq master's code.cljs.
import fs from "node:fs"
import path from "node:path"
import vm from "node:vm"

const [, , cm5, logseqSource] = process.argv
if (JSON.parse(fs.readFileSync(path.join(cm5, "package.json"), "utf8")).version !== "5.65.18")
  throw new Error("Expected CodeMirror 5.65.18")
const CodeMirror = {}
vm.runInNewContext(fs.readFileSync(path.join(cm5, "mode/meta.js"), "utf8"), { CodeMirror })
const imports = new Set([...fs.readFileSync(logseqSource, "utf8")
  .matchAll(/"codemirror\/mode\/([^/"]+)\/[^"]+"/g)].map(([, mode]) => mode))

const native = new Map(Object.entries({
  C: "stream Clike.c",
  "C++": "modern (Codemirror_ml_lang_cpp.cpp ())",
  "C#": "stream Clike.csharp",
  Java: "modern (Codemirror_ml_lang_java.java ())",
  Kotlin: "stream Clike.kotlin",
  "Objective-C": "stream Clike.objective_c",
  "Objective-C++": "stream Clike.objective_cpp",
  Scala: "stream Clike.scala",
  Squirrel: "stream Clike.squirrel",
  Dart: "stream Clike.dart",
  Clojure: "modern (Codemirror_ml_lang_clojure.clojure ())",
  ClojureScript: "modern (Codemirror_ml_lang_clojure.clojure ())",
  edn: "modern (Codemirror_ml_lang_clojure.clojure ())",
  "Closure Stylesheets (GSS)": "stream Css.gss",
  CSS: "modern (Codemirror_ml_lang_css.css ())",
  LESS: "modern (Codemirror_ml_lang_less.less ())",
  SCSS: "modern (Codemirror_ml_lang_sass.sass ())",
  Sass: "modern (Codemirror_ml_lang_sass.sass ~indented:true ())",
  "GitHub Flavored Markdown": "markdown ~code_languages Codemirror_ml_lang_markdown.extended_parser",
  Django: "modern (Codemirror_ml_lang_django_tornado.django ())",
  HAML: "modern (Codemirror_ml_lang_haml_slim.haml ())",
  Markdown: "markdown ~code_languages Codemirror_ml_lang_markdown.commonmark_parser",
  Go: "modern (Codemirror_ml_lang_go.go ())",
  HTML: "modern (Codemirror_ml_lang_html.html ())",
  HXML: "stream Haxe.hxml",
  JavaScript: "modern (Codemirror_ml_lang_javascript.javascript ())",
  JSX: "modern (Codemirror_ml_lang_javascript.javascript ~jsx:true ())",
  TypeScript: "modern (Codemirror_ml_lang_javascript.javascript ~typescript:true ())",
  "TypeScript-JSX": "modern (Codemirror_ml_lang_javascript.javascript ~jsx:true ~typescript:true ())",
  JSON: "modern (Codemirror_ml_lang_json.json ())",
  "JSON-LD": "stream Javascript.jsonld",
  Jinja2: "modern (Codemirror_ml_lang_jinja.jinja ())",
  "Embedded JavaScript": "embedded Ejs",
  "Embedded Ruby": "embedded Erb",
  "ASP.NET": "embedded Aspx",
  "Java Server Pages": "embedded Jsp",
  Lua: "modern (Codemirror_ml_lang_lua.lua ())",
  "F#": "stream Mllike.f_sharp",
  OCaml: "stream Mllike.o_caml",
  SML: "stream Mllike.sml",
  msgenny: "stream Mscgen.msgenny",
  xu: "stream Mscgen.xu",
  PHP: "modern (Codemirror_ml_lang_php.php ~plain:true ())",
  Python: "modern (Codemirror_ml_lang_python.python ())",
  Cython: "stream Python.cython",
  R: "modern (Codemirror_ml_lang_r.r ())",
  "RPM Spec": "stream Rpm.rpm_spec",
  "RPM Changes": "stream Rpm.rpm_changes",
  Rust: "modern (Codemirror_ml_lang_rust.rust ())",
  Shell: "modern (Codemirror_ml_lang_bash.bash ())",
  CQL: "stream Sql.cassandra",
  Esper: "stream Sql.esper",
  "MariaDB SQL": "stream Sql.maria_db",
  "MS SQL": "stream Sql.ms_sql",
  MySQL: "stream Sql.my_sql",
  PLSQL: "stream Sql.pl_sql",
  PostgreSQL: "stream Sql.pg_sql",
  SQL: "modern (Codemirror_ml_lang_sql.sql ())",
  SQLite: "stream Sql.sqlite",
  Slim: "modern (Codemirror_ml_lang_haml_slim.slim ~code_languages ())",
  Tornado: "modern (Codemirror_ml_lang_django_tornado.tornado ())",
  LaTeX: "stream Stex.stex_math",
  Twig: "modern (Codemirror_ml_lang_twig.twig ~base:(Codemirror_ml_lang_html.html ()) ())",
  SystemVerilog: "stream Verilog.verilog",
  "Vue.js Component": "modern (Codemirror_ml_lang_vue.vue ())",
  WebAssembly: "modern (Codemirror_ml_lang_wast.wast ())",
  XML: "modern (Codemirror_ml_lang_xml.xml ())",
  YAML: "modern (Codemirror_ml_lang_yaml.yaml ())"
}))
const modeDir = new URL("../legacy-modes/mode/", import.meta.url)
const extra = [
  {name: "Handlebars", mode: "handlebars", mime: "text/x-handlebars-template",
   ext: ["handlebars", "hbs"],
   factory: "modern (Codemirror_ml_lang_handlebars.handlebars ())"},
  {name: "Hive SQL", mode: "sql", mime: "text/x-hive", factory: "stream Sql.hive"},
  {name: "Google Query Language", mode: "sql", mime: "text/x-gql", alias: ["gql"], factory: "stream Sql.gql"},
  {name: "Greenplum SQL", mode: "sql", mime: "text/x-gpsql", factory: "stream Sql.gp_sql"},
  {name: "Spark SQL", mode: "sql", mime: "text/x-sparksql", factory: "stream Sql.spark_sql"},
  {name: "TL-Verilog", mode: "verilog", mime: "text/x-tlv", alias: ["tlv"], factory: "stream Verilog.tlv"},
  {name: "YAML Frontmatter", mode: "yaml-frontmatter",
   mime: "text/x-yaml-frontmatter", alias: ["yaml-frontmatter"],
   factory: "yaml_frontmatter ~code_languages ()"},
  {name: "Elixir", mode: "elixir", mime: "text/x-elixir", ext: ["ex", "exs"],
   file: /^mix\.lock$/, factory: "stream Elixir.elixir", appOnly: true}
]
const modes = [...CodeMirror.modeInfo, ...extra]
const string = JSON.stringify
const strings = list => "[" + list.map(string).join("; ") + "]"
const covered = new Set()
const extraMime = {
  JSON: ["application/manifest+json"],
  TypeScript: ["text/typescript"]
}
const extraAliases = {
  "Embedded JavaScript": ["ejs"],
  "Embedded Ruby": ["erb"],
  "ASP.NET": ["aspx"],
  "Java Server Pages": ["jsp"]
}
console.log(`(* Generated by generate.mjs from CodeMirror 5.65.18 mode/meta.js (MIT).
   Copyright (C) 2014 by Marijn Haverbeke <marijnh@gmail.com> and others. *)

open Codemirror_ml_legacy_modes

let stream mode =
  let language = Codemirror_ml_stream_language.define_legacy mode in
  (language, Codemirror_ml_language.Language.extension language)

let modern support =
  ( Codemirror_ml_language.Language.Support.language support,
    Codemirror_ml_language.Language.Support.extension support )

let embedded dialect =
  modern (Codemirror_ml_lang_htmlembedded.htmlembedded dialect)

let markdown ~code_languages base =
  modern (Codemirror_ml_lang_markdown.markdown ~base ~code_languages ())

let yaml_frontmatter ~code_languages () =
  modern (Codemirror_ml_lang_yaml.yaml_frontmatter
    ~content:(Support (Codemirror_ml_lang_markdown.markdown
      ~base:Codemirror_ml_lang_markdown.extended_parser ~code_languages ())))

let entries ~code_languages provider =
  [`)
for (const mode of modes) {
  if (!imports.has(mode.mode) && !mode.appOnly) continue
  const module = mode.mode.replaceAll(".", "").replaceAll("-", "_")
  const moduleName = module[0].toUpperCase() + module.slice(1)
  const mli = new URL(module + ".mli", modeDir)
  let factory = mode.factory || native.get(mode.name)
  if (!factory && fs.existsSync(mli)) {
    const firstMode = fs.readFileSync(mli, "utf8").match(/^val (\w+)\s*:[^\n]+ Mode\.t$/m)
    if (firstMode) factory = `stream ${moduleName}.${firstMode[1]}`
    if (module === "asn1") factory = "stream (Asn1.asn1 ())"
  }
  if (!factory) {
    console.error(`Missing provider: ${mode.name} (${mode.mode})`)
    continue
  }
  if (imports.has(mode.mode)) covered.add(mode.mode)
  const aliases = new Set([...(mode.alias || []), ...(extraAliases[mode.name] || [])])
  if (mode.name === "HTML") aliases.add("htmlmixed")
  if (mode.name === "TypeScript-JSX") aliases.add("tsx")
  if (modes.filter(entry => entry.mode === mode.mode).length === 1) aliases.add(mode.mode)
  const mimes = [...(mode.mimes || [mode.mime]), ...(extraMime[mode.name] || [])]
  const extensions = (mode.ext || []).filter(ext =>
    mode.name !== "HTML" || (ext !== "handlebars" && ext !== "hbs"))
  const file = mode.file ? `(Some (${string(mode.file.flags)}, ${string(mode.file.source)}))` : "None"
  console.log(`    provider ${string(mode.name)} ${strings([...aliases])}`)
  console.log(`      ${strings(mimes)} ${strings(extensions)} ${file}`)
  console.log(`      (fun () -> ${factory});`)
}
console.log("  ]")
for (const mode of imports)
  if (!modes.some(entry => entry.mode === mode))
    console.error(`Missing metadata: ${mode}`)
console.error(`Covered ${covered.size}/${imports.size} imported mode modules`)
