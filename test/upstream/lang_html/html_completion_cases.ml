(* Port of CodeMirror lang-html test/test-complete.ts at de1fbd825c6f5b2a3d4c7a6bceba328b8e4ad036.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_lang_html
open Codemirror_ml_autocomplete
open Codemirror_ml_state
open Lezer_common
module Domchange = Codemirror_ml_view.Domchange
module Editor_view = Codemirror_ml_view.Editor_view
module Language = Codemirror_ml_language.Language

let text = Utf16.of_utf8
let as_string codes = Utf16.to_utf8 (Utf16.of_code_units codes)

let fixture_language =
  let data_facet = Language.define_language_facet () in
  let rec make_tree top (Reference_trees.N (id, name, from, to_, children)) =
    let props =
      if top then
        [
          Node_type.Binding
            (Node_prop.bind Language.language_data_prop data_facet);
        ]
      else []
    in
    let term = Node_type.define ~name ~top ~error:(id = 0) ~props id in
    let children =
      List.map
        (fun (Reference_trees.N (_, _, start, _, _) as child) ->
          (start - from, Tree.Node (make_tree false child)))
        children
      |> Array.of_list
    in
    Tree.make term children ~length:(to_ - from)
  in
  let parser =
    Parser.create (fun input _fragments _ranges ->
        let doc =
          Input.read input ~from:0 ~to_:(Input.length input) |> Utf16.to_utf8
        in
        let snapshot =
          match List.assoc_opt doc Reference_trees.snapshots with
          | Some snapshot -> snapshot
          | None -> failwith ("missing pinned HTML fixture: " ^ doc)
        in
        let tree = make_tree true snapshot in
        Partial_parse.create
          ~advance:(fun () -> Partial_parse.Done tree)
          ~parsed_pos:(fun () -> Tree.length tree)
          ~stop_at:(fun _ -> ()))
  in
  Language.create ~name:"html" data_facet parser

let create_state ?(source = html_completion_source) doc pos =
  let data =
    Language.Data.set Editor.language_data source Language.Data.empty
  in
  Editor_state.create ~doc:(Change_set.String doc)
    ~selection:(Editor_selection.single pos)
    ~extensions:
      (Extension.group
         [
           Language.extension fixture_language;
           Facet.of_ (Language.data fixture_language) data;
           Facet.of_ Language.parse_clock (fun () -> 0.);
         ])
    ()

let mark input =
  let byte = String.index input '|' in
  let before = text (String.sub input 0 byte) in
  let after =
    text (String.sub input (byte + 1) (String.length input - byte - 1))
  in
  (Utf16.append before after, Utf16.length before)

let query ?(explicit = false) state pos =
  let source = List.hd (Editor.sources_at state ~pos) in
  let host : (unit, unit) Editor.host =
    {
      apply_snippet =
        (fun _ _ _ ~from:_ ~to_:_ -> failwith "unexpected snippet");
    }
  in
  match
    source.run host
      {
        state;
        pos;
        activation = (if explicit then Completion.Explicit else Implicit);
        view = None;
        aborted = (fun () -> false);
        on_abort = (fun ~on_doc_change:_ _ -> ());
      }
  with
  | Completion.Immediate result -> result
  | Async _ -> failwith "HTML completion returned an asynchronous result"

let get ?explicit ?source input =
  let doc, pos = mark input in
  query ?explicit (create_state ?source doc pos) pos

let required ?explicit ?source input =
  match get ?explicit ?source input with
  | Some result -> result
  | None -> failwith ("expected completion at " ^ input)

let label (option : (_, _) Completion.t) = as_string option.label

let apply (option : (_, _) Completion.t) =
  match option.apply with
  | Completion.Insert_text insertion -> as_string insertion
  | _ -> failwith ("expected explicit insertion for " ^ label option)

let is_kind expected (option : (_, _) Completion.t) =
  Option.map as_string option.kind = Some expected

let word = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let open_label candidate =
  String.length candidate > 1
  && candidate.[0] = '<'
  && String.for_all word (String.sub candidate 1 (String.length candidate - 1))

let sorted project options =
  List.map project options |> List.sort String.compare

let method_values = [ "delete"; "get"; "post"; "put" ]

let attribute_names ?explicit input =
  let options = (required ?explicit input).options in
  assert (options <> []);
  assert (List.for_all (is_kind "property") options)

let checks_closed_quote input =
  let result = required input in
  assert (result.to_ = Some 14);
  assert (sorted apply result.options = method_values)

let close_tag input =
  match (required input).options with
  | [ only ] -> assert (apply only = "body>")
  | _ -> failwith ("expected exactly one close tag at " ^ input)

let html_completion_cases =
  [
    ( "HTML completion completes tag names",
      fun () ->
        let options = (required "<|").options in
        assert (List.length options > 100);
        assert (
          List.for_all
            (fun option -> String.for_all word (label option))
            options) );
    ( "HTML completion doesn't complete from nothing unless explicit",
      fun () -> assert (get "|" = None) );
    ( "HTML completion completes at top level",
      fun () ->
        let options = (required ~explicit:true "|").options in
        assert (List.length options > 100);
        assert (
          List.for_all
            (fun option -> open_label (label option) && is_kind "type" option)
            options) );
    ( "HTML completion completes inside an element",
      fun () ->
        let options = (required ~explicit:true "<body>|").options in
        assert (List.length options > 100);
        assert (List.exists (fun option -> label option = "</body>") options);
        assert (
          List.for_all
            (fun option ->
              label option = "</body>" || open_label (label option))
            options) );
    ( "HTML completion completes attribute names",
      fun () -> attribute_names "<body f|" );
    ( "HTML completion completes attribute names explicitly",
      fun () -> attribute_names ~explicit:true "<body |" );
    ( "HTML completion completes attribute values",
      fun () ->
        assert (sorted label (required "<form method=|").options = method_values)
    );
    ( "HTML completion completes the 2nd attribute's values",
      fun () ->
        assert (
          sorted label (required "<form lang=en method=|").options
          = method_values) );
    ( "HTML completion keeps quotes for attribute values",
      fun () ->
        let options = (required {|<form method="||}).options in
        assert (
          sorted apply options
          = List.map (fun value -> value ^ "\"") method_values) );
    ( "HTML completion omits already closed quotes",
      fun () -> checks_closed_quote {|<form method="|"|} );
    ( "HTML completion can handle single quotes",
      fun () -> checks_closed_quote "<form method='|'" );
    ("HTML completion completes close tags", fun () -> close_tag "<body></|");
    ( "HTML completion completes partial close tags",
      fun () -> close_tag "<body></b|" );
    ( "HTML completion only completes close tags that haven't already been \
       closed",
      fun () ->
        let options =
          (required "<html><body><div><p></|</body></html>").options
        in
        assert (List.length options = 2);
        assert (List.map apply options = [ "p>"; "div>" ]) );
    ( "HTML completion includes close tag in completion after less-than",
      fun () ->
        let options = (required "<html><|").options in
        assert (
          List.exists
            (fun (option : (_, _) Completion.t) ->
              match option.apply with
              | Insert_text insertion -> as_string insertion = "/html>"
              | _ -> false)
            options) );
    ( "HTML completion completes allowed children",
      fun () ->
        let options = (required ~explicit:true "<head>|</head>").options in
        let needle = text "<div" in
        assert (
          List.for_all
            (fun option ->
              Codemirror_unicode.Utf16.index_of (text (label option)) ~needle
              = None)
            options) );
    ( "HTML completion completes allowed children after unfinished opening tag",
      fun () ->
        let options = (required "<head><|</head>").options in
        assert (
          List.for_all
            (fun option ->
              not (String.starts_with ~prefix:"div" (label option)))
            options) );
  ]

let supplemental_completion_cases =
  [
    ( "HTML completion preserves custom schema ordering and precedence",
      fun () ->
        let attrs entries =
          List.map
            (fun (name, values) -> (text name, Values (List.map text values)))
            entries
        in
        let source =
          html_completion_source_with
            ~extra_tags:
              [
                ( text "body",
                  tag_spec
                    ~attrs:(attrs [ ("method", [ "local" ]) ])
                    ~global_attrs:false
                    ~children:[ text "x-box" ]
                    () );
                ( text "x-box",
                  tag_spec ~attrs:(attrs [ ("kind", [ "solid"; "dotted" ]) ]) ()
                );
              ]
            ~extra_global_attributes:
              (attrs [ ("method", [ "global" ]); ("role", [ "custom" ]) ]
              @ [ (text "10", Free_form); (text "2", Free_form) ])
            ()
        in
        let labels ?explicit input =
          List.map label (required ?explicit ~source input).options
        in
        assert (labels ~explicit:true "<body>|" = [ "<x-box"; "</body>" ]);
        assert (labels "<body x|" = [ "method" ]);
        assert (labels "<body method=|" = [ "global" ]);
        assert (labels "<x-box kind=|" = [ "solid"; "dotted" ]);
        assert (labels "<x-box role=|" = [ "custom" ]);
        match labels "<x-box r|" with
        | "kind" :: "2" :: "10" :: "accesskey" :: _ -> ()
        | _ ->
            failwith
              "expected local names before numeric and named global attributes"
    );
    ( "HTML completion updates UTF-16 ranges after a recovered closing tag edit",
      fun () ->
        let doc, pos = mark "💡<x-box><p></|</x-box>" in
        let state = create_state doc pos in
        let before = Option.get (query state pos) in
        assert (before.from = 14 && before.to_ = Some 14);
        assert (List.map apply before.options = [ "p>" ]);
        let changes =
          Change_set.Edit
            { from = pos; to_ = None; insert = Some (String (text "p>")) }
        in
        let state =
          Editor_state.update state [ Transaction.spec ~changes () ]
          |> Transaction.state
        in
        let after = Option.get (query ~explicit:true state (pos + 2)) in
        assert (after.from = 16 && after.to_ = Some 16);
        assert (
          List.for_all
            (fun option -> not (String.starts_with ~prefix:"</" (label option)))
            after.options) );
  ]

let run cases =
  List.iter
    (fun (title, check) ->
      match check () with
      | () -> ()
      | exception exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    cases

let html_auto_close_cases =
  [
    ( "HTML auto-close emits ordered default and completion transactions",
      fun () ->
        List.iter
          (fun (marked, insertion, expected) ->
            let doc, pos = mark marked in
            let state = create_state doc pos in
            let dispatched = ref [] in
            let view =
              Editor_view.create ~state
                ~dispatch_transactions:(fun transactions view ->
                  dispatched := transactions;
                  Editor_view.update view transactions)
                ()
            in
            let inserted = Text.of_string (text insertion) in
            let edit =
              { Domchange.replaced = { from_ = pos; to_ = pos }; inserted }
            in
            let base =
              Editor_state.update state
                [
                  Editor_state.replace_selection state
                    (Change_set.Text inserted);
                ]
            in
            let handled =
              auto_close_tags_handler fixture_language view edit
                ~default:(fun () -> base)
            in
            (match (expected, !dispatched) with
            | Some (output, cursor), [ first; completion ] ->
                assert handled;
                assert (first == base);
                assert (
                  Transaction.start_state completion == Transaction.state base);
                assert (Transaction.is_user_event completion "input.complete");
                assert (Transaction.scroll_into_view completion);
                let state = Editor_view.state view in
                assert (
                  Utf16.equal (Editor_state.slice_doc state ()) (text output));
                assert (
                  Selection_range.head
                    (Editor_selection.main (Editor_state.selection state))
                  = cursor)
            | None, [] ->
                assert (not handled);
                assert (Editor_view.state view == state)
            | _ -> failwith ("unexpected HTML auto-close dispatch for " ^ marked));
            assert (Editor_view.destroy view = Ok ()))
          [
            ("<em|", ">", Some ("<em></em>", 4));
            ("<em><|", "/", Some ("<em></em>", 9));
            ("<p|>", ">", Some ("<p></p>", 3));
            ("<div><div|</div>", ">", Some ("<div><div></div></div>", 10));
            ("<em|</em>", ">", None);
            ("<br|", ">", None);
          ] );
  ]

let () =
  run html_completion_cases;
  run supplemental_completion_cases;
  run html_auto_close_cases;
  Printf.printf
    "HTML language: %d completion registrations and %d supplemental cases passed\n"
    (List.length html_completion_cases)
    (List.length supplemental_completion_cases
    + List.length html_auto_close_cases)
