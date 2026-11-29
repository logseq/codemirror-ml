(* Based on CodeMirror language-data.ts 6.5.2, commit
   e0a0578fc1d1d678bec348fd409d0100a834be34.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others (MIT). See LICENSE. *)
module Language = Codemirror_ml_language.Language
module Language_description = Codemirror_ml_language.Language_description
module Utf16 = Codemirror_unicode.Utf16

module Text = struct
  type t = Utf16.t

  let equal = Utf16.equal
  let lowercase = Codemirror_unicode.Case.to_lowercase
  let length = Utf16.length
  let code_unit_at = Utf16.get
  let sub = Utf16.sub

  let index_of text ~needle = Utf16.index_of text ~needle
end

type javascript = Js | Jsx | Ts | Tsx
type sass = Indented | Scss

type sql_dialect =
  | Cassandra
  | Maria_sql
  | Ms_sql
  | My_sql
  | Plsql
  | Postgre_sql
  | Standard_sql
  | Sqlite

type legacy_mode = { module_name : string; export : string }

type request =
  | Angular
  | Cpp
  | Css
  | Go
  | Html
  | Java
  | Javascript of javascript
  | Jinja
  | Json
  | Less
  | Liquid
  | Markdown
  | Php
  | Python
  | Rust
  | Sass of sass
  | Sql of sql_dialect
  | Vue
  | Wast
  | Xml
  | Yaml
  | Legacy of legacy_mode
  | Legacy_asn1

type 'error load_error =
  | Unavailable of request
  | Failed of { request : request; cause : 'error }

type filename_pattern =
  | Exact of string list
  | Exact_ignore_case of string
  | Nginx_conf

let ascii_lower code =
  if code >= 0x41 && code <= 0x5a then code + 0x20 else code

let matches_ascii_ci filename start literal =
  let length = String.length literal in
  let rec loop index =
    index = length
    || (ascii_lower (Utf16.get filename (start + index))
        = Char.code literal.[index]
        && loop (index + 1))
  in
  loop 0

let is_line_terminator = function
  | 0x0a | 0x0d | 0x2028 | 0x2029 -> true
  | _ -> false

let matches_nginx_conf filename =
  (* The regexp is unanchored on the left. Its dot cannot span an ECMAScript
     line terminator, and its dollar anchor requires the exact end of input. *)
  let suffix = Utf16.length filename - String.length ".conf" in
  let rec search start =
    start >= 0
    && not (is_line_terminator (Utf16.get filename start))
    && ((start <= suffix - String.length "nginx"
         && matches_ascii_ci filename start "nginx")
        || search (start - 1))
  in
  suffix >= String.length "nginx"
  && matches_ascii_ci filename suffix ".conf"
  && search (suffix - 1)

let text value =
  match Utf16.of_utf8 value with
  | Ok units -> units
  | Error _ -> invalid_arg "Language_data: invalid UTF-8 in catalog"

let filename_matcher = function
  | Exact literals ->
      let literals = List.map text literals in
      fun filename -> List.exists (Utf16.equal filename) literals
  | Exact_ignore_case literal ->
      fun filename ->
        Utf16.length filename = String.length literal
        && matches_ascii_ci filename 0 literal
  | Nginx_conf -> matches_nginx_conf

type entry = {
  name : Utf16.t;
  aliases : Utf16.t list;
  extensions : Utf16.t list;
  filename : (Utf16.t -> bool) option;
  request : request;
}

let entry ?(aliases = []) ?(extensions = []) ?filename name request =
  { name = text name;
    aliases = List.map text aliases;
    extensions = List.map text extensions;
    filename = Option.map filename_matcher filename;
    request }

let legacy module_name export ?aliases ?extensions ?filename name =
  entry ?aliases ?extensions ?filename name (Legacy { module_name; export })

let catalog =
  [
    entry ~extensions:[ "c"; "h"; "ino" ] "C" Cpp;
    entry ~aliases:[ "cpp" ] ~extensions:[ "cpp"; "c++"; "cc"; "cxx"; "hpp"; "h++"; "hh"; "hxx" ] "C++" Cpp;
    entry ~aliases:[ "cassandra" ] ~extensions:[ "cql" ] "CQL" (Sql Cassandra);
    entry ~extensions:[ "css" ] "CSS" Css;
    entry ~extensions:[ "go" ] "Go" Go;
    entry ~aliases:[ "xhtml" ] ~extensions:[ "html"; "htm"; "handlebars"; "hbs" ] "HTML" Html;
    entry ~extensions:[ "java" ] "Java" Java;
    entry ~aliases:[ "ecmascript"; "js"; "node" ] ~extensions:[ "js"; "mjs"; "cjs" ] "JavaScript" (Javascript Js);
    entry ~extensions:[ "j2"; "jinja"; "jinja2" ] "Jinja" Jinja;
    entry ~aliases:[ "json5" ] ~extensions:[ "json"; "map" ] "JSON" Json;
    entry ~extensions:[ "jsx" ] "JSX" (Javascript Jsx);
    entry ~extensions:[ "less" ] "LESS" Less;
    entry ~extensions:[ "liquid" ] "Liquid" Liquid;
    entry "MariaDB SQL" (Sql Maria_sql);
    entry ~extensions:[ "md"; "markdown"; "mkd" ] "Markdown" Markdown;
    entry "MS SQL" (Sql Ms_sql);
    entry "MySQL" (Sql My_sql);
    entry ~extensions:[ "php"; "php3"; "php4"; "php5"; "php7"; "phtml" ] "PHP" Php;
    entry ~extensions:[ "pls" ] "PLSQL" (Sql Plsql);
    entry "PostgreSQL" (Sql Postgre_sql);
    entry ~extensions:[ "BUILD"; "bzl"; "py"; "pyw" ] ~filename:(Exact [ "BUCK"; "BUILD" ]) "Python" Python;
    entry ~extensions:[ "rs" ] "Rust" Rust;
    entry ~extensions:[ "sass" ] "Sass" (Sass Indented);
    entry ~extensions:[ "scss" ] "SCSS" (Sass Scss);
    entry ~extensions:[ "sql" ] "SQL" (Sql Standard_sql);
    entry "SQLite" (Sql Sqlite);
    entry ~extensions:[ "tsx" ] "TSX" (Javascript Tsx);
    entry ~aliases:[ "ts" ] ~extensions:[ "ts"; "mts"; "cts" ] "TypeScript" (Javascript Ts);
    entry ~extensions:[ "wat"; "wast" ] "WebAssembly" Wast;
    entry ~aliases:[ "rss"; "wsdl"; "xsd" ] ~extensions:[ "xml"; "xsl"; "xsd"; "svg" ] "XML" Xml;
    entry ~aliases:[ "yml" ] ~extensions:[ "yaml"; "yml" ] "YAML" Yaml;
    legacy "apl" "apl" ~extensions:[ "dyalog"; "apl" ] "APL";
    legacy "asciiarmor" "asciiArmor" ~aliases:[ "asciiarmor" ] ~extensions:[ "asc"; "pgp"; "sig" ] "PGP";
    entry ~extensions:[ "asn"; "asn1" ] "ASN.1" Legacy_asn1;
    legacy "asterisk" "asterisk" ~filename:(Exact_ignore_case "extensions.conf") "Asterisk";
    legacy "brainfuck" "brainfuck" ~extensions:[ "b"; "bf" ] "Brainfuck";
    legacy "cobol" "cobol" ~extensions:[ "cob"; "cpy" ] "Cobol";
    legacy "clike" "csharp" ~aliases:[ "csharp"; "cs" ] ~extensions:[ "cs" ] "C#";
    legacy "clojure" "clojure" ~extensions:[ "clj"; "cljc"; "cljx" ] "Clojure";
    legacy "clojure" "clojure" ~extensions:[ "cljs" ] "ClojureScript";
    legacy "css" "gss" ~extensions:[ "gss" ] "Closure Stylesheets (GSS)";
    legacy "cmake" "cmake" ~extensions:[ "cmake"; "cmake.in" ] ~filename:(Exact [ "CMakeLists.txt" ]) "CMake";
    legacy "coffeescript" "coffeeScript" ~aliases:[ "coffee"; "coffee-script" ] ~extensions:[ "coffee" ] "CoffeeScript";
    legacy "commonlisp" "commonLisp" ~aliases:[ "lisp" ] ~extensions:[ "cl"; "lisp"; "el" ] "Common Lisp";
    legacy "cypher" "cypher" ~extensions:[ "cyp"; "cypher" ] "Cypher";
    legacy "python" "cython" ~extensions:[ "pyx"; "pxd"; "pxi" ] "Cython";
    legacy "crystal" "crystal" ~extensions:[ "cr" ] "Crystal";
    legacy "d" "d" ~extensions:[ "d" ] "D";
    legacy "clike" "dart" ~extensions:[ "dart" ] "Dart";
    legacy "diff" "diff" ~extensions:[ "diff"; "patch" ] "diff";
    legacy "dockerfile" "dockerFile" ~filename:(Exact [ "Dockerfile" ]) "Dockerfile";
    legacy "dtd" "dtd" ~extensions:[ "dtd" ] "DTD";
    legacy "dylan" "dylan" ~extensions:[ "dylan"; "dyl"; "intr" ] "Dylan";
    legacy "ebnf" "ebnf" "EBNF";
    legacy "ecl" "ecl" ~extensions:[ "ecl" ] "ECL";
    legacy "clojure" "clojure" ~extensions:[ "edn" ] "edn";
    legacy "eiffel" "eiffel" ~extensions:[ "e" ] "Eiffel";
    legacy "elm" "elm" ~extensions:[ "elm" ] "Elm";
    legacy "erlang" "erlang" ~extensions:[ "erl" ] "Erlang";
    legacy "sql" "esper" "Esper";
    legacy "factor" "factor" ~extensions:[ "factor" ] "Factor";
    legacy "fcl" "fcl" "FCL";
    legacy "forth" "forth" ~extensions:[ "forth"; "fth"; "4th" ] "Forth";
    legacy "fortran" "fortran" ~extensions:[ "f"; "for"; "f77"; "f90"; "f95" ] "Fortran";
    legacy "mllike" "fSharp" ~aliases:[ "fsharp" ] ~extensions:[ "fs" ] "F#";
    legacy "gas" "gas" ~extensions:[ "s" ] "Gas";
    legacy "gherkin" "gherkin" ~extensions:[ "feature" ] "Gherkin";
    legacy "groovy" "groovy" ~extensions:[ "groovy"; "gradle" ] ~filename:(Exact [ "Jenkinsfile" ]) "Groovy";
    legacy "haskell" "haskell" ~extensions:[ "hs" ] "Haskell";
    legacy "haxe" "haxe" ~extensions:[ "hx" ] "Haxe";
    legacy "haxe" "hxml" ~extensions:[ "hxml" ] "HXML";
    legacy "http" "http" "HTTP";
    legacy "idl" "idl" ~extensions:[ "pro" ] "IDL";
    legacy "javascript" "jsonld" ~aliases:[ "jsonld" ] ~extensions:[ "jsonld" ] "JSON-LD";
    legacy "julia" "julia" ~extensions:[ "jl" ] "Julia";
    legacy "clike" "kotlin" ~extensions:[ "kt"; "kts" ] "Kotlin";
    legacy "livescript" "liveScript" ~aliases:[ "ls" ] ~extensions:[ "ls" ] "LiveScript";
    legacy "lua" "lua" ~extensions:[ "lua" ] "Lua";
    legacy "mirc" "mirc" ~extensions:[ "mrc" ] "mIRC";
    legacy "mathematica" "mathematica" ~extensions:[ "m"; "nb"; "wl"; "wls" ] "Mathematica";
    legacy "modelica" "modelica" ~extensions:[ "mo" ] "Modelica";
    legacy "mumps" "mumps" ~extensions:[ "mps" ] "MUMPS";
    legacy "mbox" "mbox" ~extensions:[ "mbox" ] "Mbox";
    legacy "nginx" "nginx" ~filename:(Nginx_conf) "Nginx";
    legacy "nsis" "nsis" ~extensions:[ "nsh"; "nsi" ] "NSIS";
    legacy "ntriples" "ntriples" ~extensions:[ "nt"; "nq" ] "NTriples";
    legacy "clike" "objectiveC" ~aliases:[ "objective-c"; "objc" ] ~extensions:[ "m" ] "Objective-C";
    legacy "clike" "objectiveCpp" ~aliases:[ "objective-c++"; "objc++" ] ~extensions:[ "mm" ] "Objective-C++";
    legacy "mllike" "oCaml" ~extensions:[ "ml"; "mli"; "mll"; "mly" ] "OCaml";
    legacy "octave" "octave" ~extensions:[ "m" ] "Octave";
    legacy "oz" "oz" ~extensions:[ "oz" ] "Oz";
    legacy "pascal" "pascal" ~extensions:[ "p"; "pas" ] "Pascal";
    legacy "perl" "perl" ~extensions:[ "pl"; "pm" ] "Perl";
    legacy "pig" "pig" ~extensions:[ "pig" ] "Pig";
    legacy "powershell" "powerShell" ~extensions:[ "ps1"; "psd1"; "psm1" ] "PowerShell";
    legacy "properties" "properties" ~aliases:[ "ini"; "properties" ] ~extensions:[ "properties"; "ini"; "in" ] "Properties files";
    legacy "protobuf" "protobuf" ~extensions:[ "proto" ] "ProtoBuf";
    legacy "pug" "pug" ~aliases:[ "jade" ] ~extensions:[ "pug"; "jade" ] "Pug";
    legacy "puppet" "puppet" ~extensions:[ "pp" ] "Puppet";
    legacy "q" "q" ~extensions:[ "q" ] "Q";
    legacy "r" "r" ~aliases:[ "rscript" ] ~extensions:[ "r"; "R" ] "R";
    legacy "rpm" "rpmChanges" "RPM Changes";
    legacy "rpm" "rpmSpec" ~extensions:[ "spec" ] "RPM Spec";
    legacy "ruby" "ruby" ~aliases:[ "jruby"; "macruby"; "rake"; "rb"; "rbx" ] ~extensions:[ "rb" ] ~filename:(Exact [ "Gemfile"; "Rakefile" ]) "Ruby";
    legacy "sas" "sas" ~extensions:[ "sas" ] "SAS";
    legacy "clike" "scala" ~extensions:[ "scala" ] "Scala";
    legacy "scheme" "scheme" ~extensions:[ "scm"; "ss" ] "Scheme";
    legacy "shell" "shell" ~aliases:[ "bash"; "sh"; "zsh" ] ~extensions:[ "sh"; "ksh"; "bash" ] ~filename:(Exact [ "PKGBUILD" ]) "Shell";
    legacy "sieve" "sieve" ~extensions:[ "siv"; "sieve" ] "Sieve";
    legacy "smalltalk" "smalltalk" ~extensions:[ "st" ] "Smalltalk";
    legacy "solr" "solr" "Solr";
    legacy "mllike" "sml" ~extensions:[ "sml"; "sig"; "fun"; "smackspec" ] "SML";
    legacy "sparql" "sparql" ~aliases:[ "sparul" ] ~extensions:[ "rq"; "sparql" ] "SPARQL";
    legacy "spreadsheet" "spreadsheet" ~aliases:[ "excel"; "formula" ] "Spreadsheet";
    legacy "clike" "squirrel" ~extensions:[ "nut" ] "Squirrel";
    legacy "stylus" "stylus" ~extensions:[ "styl" ] "Stylus";
    legacy "swift" "swift" ~extensions:[ "swift" ] "Swift";
    legacy "stex" "stex" "sTeX";
    legacy "stex" "stex" ~aliases:[ "tex" ] ~extensions:[ "text"; "ltx"; "tex" ] "LaTeX";
    legacy "verilog" "verilog" ~extensions:[ "v"; "sv"; "svh" ] "SystemVerilog";
    legacy "tcl" "tcl" ~extensions:[ "tcl" ] "Tcl";
    legacy "textile" "textile" ~extensions:[ "textile" ] "Textile";
    legacy "tiddlywiki" "tiddlyWiki" "TiddlyWiki";
    legacy "tiki" "tiki" "Tiki wiki";
    legacy "toml" "toml" ~extensions:[ "toml" ] "TOML";
    legacy "troff" "troff" ~extensions:[ "1"; "2"; "3"; "4"; "5"; "6"; "7"; "8"; "9" ] "Troff";
    legacy "ttcn" "ttcn" ~extensions:[ "ttcn"; "ttcn3"; "ttcnpp" ] "TTCN";
    legacy "ttcn-cfg" "ttcnCfg" ~extensions:[ "cfg" ] "TTCN_CFG";
    legacy "turtle" "turtle" ~extensions:[ "ttl" ] "Turtle";
    legacy "webidl" "webIDL" ~extensions:[ "webidl" ] "Web IDL";
    legacy "vb" "vb" ~extensions:[ "vb" ] "VB.NET";
    legacy "vbscript" "vbScript" ~extensions:[ "vbs" ] "VBScript";
    legacy "velocity" "velocity" ~extensions:[ "vtl" ] "Velocity";
    legacy "verilog" "verilog" ~extensions:[ "v" ] "Verilog";
    legacy "vhdl" "vhdl" ~extensions:[ "vhd"; "vhdl" ] "VHDL";
    legacy "xquery" "xQuery" ~extensions:[ "xy"; "xquery"; "xq"; "xqm"; "xqy" ] "XQuery";
    legacy "yacas" "yacas" ~extensions:[ "ys" ] "Yacas";
    legacy "z80" "z80" ~extensions:[ "z80" ] "Z80";
    legacy "mscgen" "mscgen" ~extensions:[ "mscgen"; "mscin"; "msc" ] "MscGen";
    legacy "mscgen" "xu" ~extensions:[ "xu" ] "Xù";
    legacy "mscgen" "msgenny" ~extensions:[ "msgenny" ] "MsGenny";
    entry ~extensions:[ "vue" ] "Vue" Vue;
    entry "Angular Template" Angular;
  ]

module Make (Async : Language_description.Async) = struct
  module Description = Language_description.Make (Text) (Async)

  type 'error description =
    (Language.Support.t, 'error load_error) Description.t

  type 'error loader = request -> (Language.Support.t, 'error load_error) result Async.t

  let default_loader request =
    let support =
      match request with
      | Legacy { module_name; export } ->
          Legacy_provider.find ~module_name ~export
      | Legacy_asn1 -> Legacy_provider.find ~module_name:"asn1" ~export:"asn1"
      | _ -> None
    in
    Async.return
      (match support with
      | Some support -> Ok support
      | None -> Error (Unavailable request))

  let languages ?(load = default_loader) () =
    List.map
      (fun { name; aliases; extensions; filename; request } ->
        Description.create ~name ~aliases ~extensions ?filename
          (Load { load = (fun () -> load request); support = None }))
      catalog
end
