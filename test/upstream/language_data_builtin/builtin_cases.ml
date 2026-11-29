module State = Codemirror_ml_state
module Language = Codemirror_ml_language.Language
module Tree = Lezer_common.Tree

module Builtin = Codemirror_ml_language_data_builtin.Make (struct
  type 'a t = 'a

  let return value = value
  let map f value = f value
end)

module Description = Builtin.Catalog.Description

let check_bundled_providers () =
  let catalog = Builtin.languages () in
  let check_provider (name, source, top) =
    let description =
      match Description.match_language_name ~fuzzy:false catalog (State.Utf16.of_utf8 name) with
      | Some description -> description
      | None -> failwith ("Missing catalog entry for " ^ name)
    in
    let support =
      match Description.load description with
      | Ok support -> support
      | Error _ -> failwith ("No bundled support for " ^ name)
    in
    let source = State.Utf16.of_utf8 source in
    let state =
      State.Editor_state.create ~doc:(State.Change_set.String source)
        ~extensions:
          (State.Extension.group
             [ Language.Support.extension support;
               State.Facet.of_ Language.parse_clock (fun () -> 0.) ])
        ()
    in
    let tree = Language.syntax_tree state in
    let actual_top = Tree.Syntax_node.name (Tree.top_node tree) in
    let expected_length = State.Utf16.length source in
    let actual_length = Tree.length tree in
    if actual_top <> top || actual_length <> expected_length then
      failwith
        (Printf.sprintf "Bundled parse for %s: expected %s(%d), got %s(%d)"
           name top expected_length actual_top actual_length)
  in
  let sql name = (name, "select 1", "Script") in
  let providers =
    [ ("Angular Template", "<p>{{name}}</p>", "Document");
      ("C", "int main() {}", "Program");
      ("C++", "namespace demo {}", "Program");
      sql "CQL";
      ("CSS", {|.x { content: "🌿"; }|}, "StyleSheet");
      ("Go", "package main", "SourceFile");
      ("HTML", "<p>🌿</p>", "Document");
      ("Java", {|class Example { String value = "🌿"; }|}, "Program");
      ("JavaScript", "const n = 2", "Script");
      ("Jinja", "<p>{{ name }}</p>", "Template");
      ("JSON", {|{"value": "🌿"}|}, "JsonText");
      ("JSX", "const node = <p>🌿</p>", "Script");
      ("LESS", ".x { color: red; }", "StyleSheet");
      ("Liquid", "<p>{{ name }}</p>", "Template");
      sql "MariaDB SQL";
      ("Markdown", "# 🌿", "Document");
      sql "MS SQL";
      sql "MySQL";
      ("PHP", "<?php echo 1; ?>", "Template");
      sql "PLSQL";
      sql "PostgreSQL";
      ("Python", "def main():\n    pass", "Script");
      ("Rust", {|fn main() { let v = "🌿"; }|}, "SourceFile");
      ("Sass", ".x\n  color: red", "StyleSheet");
      ("SCSS", ".x { color: red; }", "StyleSheet");
      sql "SQL";
      sql "SQLite";
      ("TSX", "const node: JSX.Element = <p />", "Script");
      ("TypeScript", "const n: number = 2", "Script");
      ("WebAssembly", {|(module (data "🌿"))|}, "Module");
      ("XML", "<p>🌿</p>", "Document");
      ("YAML", "value: 🌿", "Stream");
      ("Vue", "<p>{{name}}</p>", "Document") ]
  in
  if List.length providers <> List.length catalog then
    failwith "Bundled test cases must cover every catalog description";
  List.iter check_provider providers

let cases =
  [ ("bundled catalog installs production parsers", check_bundled_providers) ]

let () = List.iter (fun (_, run) -> run ()) cases
