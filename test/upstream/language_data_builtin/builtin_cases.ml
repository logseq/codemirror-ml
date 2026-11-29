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
  let check_provider (filename, source, top) =
    let description =
      match Description.match_filename catalog (State.Utf16.of_utf8 filename) with
      | Some description -> description
      | None -> failwith ("Missing catalog entry for " ^ filename)
    in
    let support =
      match Description.load description with
      | Ok support -> support
      | Error _ -> failwith ("No bundled support for " ^ filename)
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
    if actual_top <> top || Tree.length tree <> State.Utf16.length source then
      failwith ("Unexpected bundled parse for " ^ filename)
  in
  List.iter check_provider
    [ ("file.css", {|.x { content: "🌿"; }|}, "StyleSheet");
      ("file.java", {|class Example { String value = "🌿"; }|}, "Program");
      ("file.json", {|{"value": "🌿"}|}, "JsonText");
      ("file.rs", {|fn main() { let v = "🌿"; }|}, "SourceFile");
      ("file.wat", {|(module (data "🌿"))|}, "Module") ]

let cases =
  [ ("bundled catalog installs production parsers", check_bundled_providers) ]

let () = List.iter (fun (_, run) -> run ()) cases
