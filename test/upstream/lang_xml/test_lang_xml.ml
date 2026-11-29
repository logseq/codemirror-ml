(* Ported from @codemirror/lang-xml 6.1.0 test/test-complete.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_state
open Codemirror_ml_language
open Codemirror_ml_autocomplete
open Codemirror_ml_lang_xml
module View = Codemirror_ml_view.Editor_view
module Domchange = Codemirror_ml_view.Domchange
module Tree = Lezer_common.Tree
module Node = Lezer_common.Syntax_node
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let str = Utf16.of_utf8

let state support doc =
  let marker = String.index doc '|' in
  let before = String.sub doc 0 marker in
  let after = String.sub doc (marker + 1) (String.length doc - marker - 1) in
  let pos = Utf16.length (str before) in
  Editor_state.create ~doc:(Change_set.String (str (before ^ after)))
    ~selection:(Editor_selection.single pos)
    ~extensions:(Extension.group
      [ Language.Support.extension support; Facet.of_ Language.parse_clock (fun () -> 0.) ]) ()

let head state =
  Editor_state.selection state |> Editor_selection.main |> Selection_range.head

let get ?(explicit = true) ?(support = xml ()) doc =
  let state = state support doc in
  let pos = head state in
  let source = List.hd (Editor.sources_at state ~pos) in
  let host = {
    Editor.apply_snippet = (fun _ () _ ~from:_ ~to_:_ -> failwith "unexpected snippet");
  } in
  let context = {
    Completion.state; pos;
    activation = (if explicit then Completion.Explicit else Completion.Implicit);
    view = None;
    aborted = (fun () -> false);
    on_abort = (fun ~on_doc_change:_ _ -> ());
  } in
  match source.run host context with
  | Completion.Immediate result -> result
  | Completion.Async _ -> failwith "XML completion should be synchronous"

let label units = Utf16.(to_utf8 (of_code_units units))

let labels = function
  | None -> ""
  | Some (result : (_, _, _, _) Completion.source_result) ->
      let boost (item : (_, _) Completion.t) = Option.value ~default:0. item.boost in
      let order (a : (_, _) Completion.t) (b : (_, _) Completion.t) =
        let order = Float.compare (boost b) (boost a) in
        if order = 0 then String.compare (label a.label) (label b.label) else order
      in
      List.sort order result.options
      |> List.map (fun item -> label item.Completion.label)
      |> String.concat ", "

let expect expected actual =
  if expected <> actual then
    failwith (Printf.sprintf "expected %S, got %S" expected actual)

let values names = List.map (fun name -> Value (str name)) names
let attr_name name = Attribute_name (str name)
let keyword = {
  fields = (fun _ base -> { base with kind = Some (Utf16.to_code_units (str "keyword")) });
}

let schema1 =
  xml
    ~elements:[
      element ~top:true ~children:[ str "head"; str "body" ] ~completion:keyword
        ~attributes:[
          attr_name "attr1";
          attr_name "attr2";
          Attribute_spec (attr ~values:(values [ "x"; "y" ]) ~completion:keyword (str "attr3"));
        ] (str "doc");
      element ~attributes:[ attr_name "attr2" ] (str "head");
      element ~children:[] (str "body");
    ]
    ~attributes:[
      attr ~values:(values [ "one"; "two" ]) (str "attr2");
      attr ~global:true (str "attrglobal");
    ] ()

let schema_labels doc = labels (get ~support:schema1 doc)
let kind (item : (_, _) Completion.t) = label (Option.get item.kind)

let lang_xml_cases =
  [
    ("XML completion completes closing tags",
     fun () -> expect "</foo>" (labels (get "<foo>|")));
    ("XML completion completes attributes after a tag name",
     fun () -> expect "attr1, attr2, attr3, attrglobal" (schema_labels "<doc |"));
    ("XML completion completes attributes after a partial name",
     fun () -> expect "attr1, attr2, attr3, attrglobal" (schema_labels "<doc att|>"));
    ("XML completion completes attributes after another attribute",
     fun () -> expect "attr1, attr2, attr3, attrglobal" (schema_labels "<doc attr1=\"ok\" |>"));
    ("XML completion completes attribute values",
     fun () -> expect "\"one\", \"two\"" (schema_labels "<doc attr2=|>"));
    ("XML completion completes partial attribute values",
     fun () -> expect "\"one\", \"two\"" (schema_labels "<doc attr2=\"o|>"));
    ("XML completion completes locally defined attribute values",
     fun () -> expect "\"x\", \"y\"" (schema_labels "<doc attr3=|"));
    ("XML completion doesn't complete for attributes without values",
     fun () -> expect "" (schema_labels "<doc attr1=|"));
    ("XML completion completes tag names after a partial name",
     fun () -> expect "body, head" (schema_labels "<doc><b|</doc>"));
    ("XML completion completes tag names after a tag start",
     fun () -> expect "body, head" (schema_labels "<doc><|</doc>"));
    ("XML completion completes closing tag names",
     fun () ->
       expect "doc>" (schema_labels "<doc></|");
       expect "doc>" (schema_labels "<doc></d|"));
    ("XML completion completes tags when in text",
     fun () -> expect "</doc>, <body, <head" (schema_labels "<doc>foo|bar"));
    ("XML completion doesn't complete close tags for already-closed elements",
     fun () -> expect "<body, <head" (schema_labels "<doc>|</doc>"));
    ("XML completion only completes tags when explicit is true",
     fun () -> expect "" (labels (get ~support:schema1 ~explicit:false "<doc>|</doc>")));
    ("XML completion can attach extra info to completions",
     fun () ->
       let tags = Option.get (get ~support:schema1 "<d|") in
       expect "keyword" (kind (List.hd tags.options));
       let attrs = Option.get (get ~support:schema1 "<doc attr|") in
       let item = List.find (fun option -> label option.Completion.label = "attr3") attrs.options in
       expect "keyword" (kind item));
    ("XML completion completes the top element",
     fun () -> expect "<doc" (schema_labels "|"));
    ("XML completion completes pre-provided text",
     fun () ->
       let support = xml ~elements:[
         element ~text_content:[ str "true"; str "false" ] ~children:[] (str "top")
       ] () in
       expect "</top>, false, true" (labels (get ~support "<top>|"));
       expect "" (labels (get ~support "<top>a|</top>")));
  ]

let require title condition = if not condition then failwith title

let editor_integration () =
  let support = xml () in
  let doc = state support "<doc>|\ncontent\n</doc>" in
  require "XML fold range"
    (Fold.foldable doc ~line_start:0 ~line_end:5 = Some { from = 5; to_ = 14 });
  require "XML body indent" (Indent.get_indentation_at doc 6 = Some 2);
  require "XML closing indent" (Indent.get_indentation_at doc 14 = Some 0);
  let comment = List.hd (Editor_state.language_data_at doc Language.Data.comment_tokens 6) in
  let block = Option.get comment.block in
  require "XML comment tokens"
    (comment.line = None && Utf16.equal block.opening (str "<!--")
     && Utf16.equal block.closing (str "-->"));
  let trigger = List.hd (Editor_state.language_data_at doc Indent.indent_on_input_rule 6) in
  require "XML indentation trigger" (trigger (str "\t</") && not (trigger (str "a</")));
  let node = Tree.resolve (Language.syntax_tree doc) 1 in
  let handle = Option.get (Node.prop node Language.bracket_matching_handle) in
  let name = Option.get (handle node) in
  require "XML bracket matching handle"
    (Node.name name = "TagName" && Node.from name = 1 && Node.to_ name = 4);
  let bad = state support "<doc></|bad>" in
  let name = Tree.resolve (Language.syntax_tree bad) 8 in
  let style = Option.get (Highlight.get_style_tags name) in
  require "mismatched tag highlighting" (style.tags = [ Highlight.Tags.tag_name; Highlight.Tags.invalid ]);
  let result = Option.get (get ~support "<doc>😀</d|>") in
  require "UTF-16 closing completion replacement" (result.from = 9 && result.to_ = Some 11);
  let value = Option.get (get ~support:schema1 "<doc attr2=\"o|\">") in
  require "closing quote included in replacement" (value.from = 11 && value.to_ = Some 14)

let auto_close_integration () =
  let input_handler : input_handler_facet = Facet.define_list () in
  let run ?(enabled = true) ?(composing = false) doc text expected expected_head handled =
    let state = state (xml ~input_handler ~auto_close_tags:enabled ()) doc in
    let batches = ref [] in
    let view = View.create ~state
        ~dispatch_transactions:(fun transactions view ->
          batches := List.map (fun tr -> Transaction.annotation tr Transaction.user_event) transactions;
          View.update view transactions) () in
    View.set_composing view composing;
    let pos = head state and text = str text in
    let inserted = Editor_state.to_text state text in
    let edit : Domchange.edit = { replaced = { from_ = pos; to_ = pos }; inserted } in
    let base =
      lazy (Editor_state.update state
        [ Editor_state.replace_selection state (Change_set.Text inserted);
          Transaction.spec ~user_event:"input.type" () ]) in
    let default () = Lazy.force base in
    let handlers = Editor_state.facet state input_handler in
    let claimed = List.exists (fun handler -> handler view edit ~default) handlers in
    require "XML input handling" (claimed = handled);
    if not claimed then Result.get_ok (View.dispatch view (default ()));
    let next = View.state view in
    expect expected (Utf16.to_utf8 (Editor_state.slice_doc next ()));
    require "XML selection after tag completion" (head next = expected_head);
    let events = if handled then [ Some "input.type"; Some "input.complete" ] else [ Some "input.type" ] in
    require "XML dispatch order and annotations" (!batches = events);
    Result.get_ok (View.destroy view)
  in
  run "<doc|" ">" "<doc></doc>" 5 true;
  run "<doc><|" "/" "<doc></doc>" 11 true;
  run "<doc|></doc>" ">" "<doc>></doc>" 5 false;
  run ~enabled:false "<doc|" ">" "<doc>" 5 false;
  run ~composing:true "<doc|" ">" "<doc>" 5 false

let () =
  List.iter (fun (title, run) ->
      try run () with Failure msg -> failwith (title ^ ": " ^ msg))
    lang_xml_cases;
  editor_integration ();
  auto_close_integration ();
  let count = List.length lang_xml_cases in
  Printf.printf "%d/%d pinned @codemirror/lang-xml cases passed; 2 supplemental editor groups\n%!" count count
