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

type 'error load_error =
  | Unavailable of request
  | Failed of { request : request; cause : 'error }

let text value =
  match Utf16.of_utf8 value with
  | Ok units -> units
  | Error _ -> invalid_arg "Language_data: invalid UTF-8 in catalog"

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
    filename;
    request }

let python_filenames = List.map text [ "BUCK"; "BUILD" ]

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
    entry ~extensions:[ "BUILD"; "bzl"; "py"; "pyw" ] ~filename:(fun filename -> List.exists (Utf16.equal filename) python_filenames) "Python" Python;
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
    entry ~extensions:[ "vue" ] "Vue" Vue;
    entry "Angular Template" Angular;
  ]

module Make (Async : Language_description.Async) = struct
  module Description = Language_description.Make (Text) (Async)

  type 'error description =
    (Language.Support.t, 'error load_error) Description.t

  type 'error loader = request -> (Language.Support.t, 'error load_error) result Async.t

  let default_loader request = Async.return (Error (Unavailable request))

  let languages ?(load = default_loader) () =
    List.map
      (fun { name; aliases; extensions; filename; request } ->
        Description.create ~name ~aliases ~extensions ?filename
          (Load { load = (fun () -> load request); support = None }))
      catalog
end
