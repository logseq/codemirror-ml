(* Source-derived cases for @codemirror/merge src/unified.ts
   d206cc871bf9f8bdaaa46e1030265da8bce468b5. *)

open Codemirror_ml_state
open Codemirror_merge
open Codemirror_ml_view
module Utf16 = Codemirror_ml_state.Utf16
module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let check label condition = if not condition then failwith label
let string value = Change_set.String (Utf16.of_utf8 value)
let text doc = Utf16.to_utf8 (Text.to_string doc)
let state = Editor_view.state
let current view = Editor_state.doc (state view)
let original view = Unified.get_original_doc (state view)
let chunks view = fst (Option.get (Merge.get_chunks (state view)))

let editor ?(extensions = []) ~unified doc =
  Editor_view.create ~doc:(string doc)
    ~extensions:(Codemirror_ml_state.Extension.group (unified :: extensions))
    ()

let edit from to_ value =
  Change_set.Edit { from; to_ = Some to_; insert = Some (string value) }

let dispatch view spec =
  check "editor dispatch succeeds"
    (Editor_view.dispatch_specs view [ spec ] = Ok ())

let deletion_widgets view =
  let doc_length = Text.length (current view) in
  let found = ref [] in
  List.iter
    (function
      | Editor_view.Dynamic _ -> ()
      | Static set ->
          Decoration.iter_height_spans [ set ] ~from:0 ~to_:doc_length
            ~span:(fun ~from:_ ~to_:_ -> ())
            ~point:(fun ~from ~to_:_ value ->
              match Decoration.widget_of value with
              | Some widget when Unified.is_deletion widget ->
                  found := (from, widget) :: !found
              | _ -> ()))
    (Editor_state.facet (state view) Editor_view.decorations);
  List.rev !found

let widget view = snd (List.hd (deletion_widgets view))
let deletion view = Option.get (Unified.deletion ~view (widget view))

let line_text line =
  Utf16.to_utf8
    (Utf16.concat
       (List.map (fun (segment : Unified.segment) -> segment.text) line))

let original_and_joint_updates () =
  let initial = "one\rtwo\r\n😀 three" in
  let view =
    editor
      ~unified:(Unified.unified_merge_view ~original:(string initial) ())
      ""
  in
  let orig = original view in
  check "original splits on CRLF while preserving lone CR"
    (Text.lines orig = 2 && text orig = "one\rtwo\n😀 three");
  let a = String.concat "\n" [ "alpha"; "old 😀 line"; "last old" ] in
  let b = String.concat "\n" [ "alpha"; "new 😀 line"; "last current" ] in
  let view =
    editor ~unified:(Unified.unified_merge_view ~original:(string a) ()) b
  in
  let changes_a =
    Change_set.of_spec ~length:(Text.length (original view)) (edit 6 9 "a-new")
  in
  let update = Unified.original_doc_change_effect (state view) changes_a in
  let edit_b = edit 10 12 "猫" in
  dispatch view (Transaction.spec ~changes:edit_b ~effects:[ update ] ());
  check "original effect applies only to A"
    (text (original view) = "alpha\na-new 😀 line\nlast old");
  check "editor edit applies UTF-16 offsets only to B"
    (text (current view) = "alpha\nnew 猫 line\nlast current");
  check "incremental A+B diff matches full reconstruction"
    (chunks view = Chunk.build (original view) (current view))

let command_outcomes () =
  let saw = ref [] in
  let listener update =
    List.iter
      (fun tr ->
        if Transaction.is_user_event tr "accept" then saw := "accept" :: !saw
        else if Transaction.is_user_event tr "revert" then
          saw := "revert" :: !saw)
      (View_update.transactions update)
  in
  let extensions = [ Facet.of_ Editor_view.update_listener listener ] in
  let make a b =
    editor ~extensions
      ~unified:(Unified.unified_merge_view ~original:(string a) ())
      b
  in
  let cases =
    [
      ("before\nold 🌕", "before\nnew 😀");
      ("before\nold", "before");
      ("before", "before\nnew");
      ("old\nnext", "new\nnext");
      ("only", "");
      ("", "only");
    ]
  in
  List.iter
    (fun (old, edited) ->
      let view = make old edited in
      let at = Chunk.end_b (List.hd (chunks view)) in
      check "accept at inclusive chunk end" (Unified.accept_chunk ~pos:at view);
      check "accept updates A and preserves B"
        (text (original view) = edited
        && text (current view) = edited
        && chunks view = []);
      check "accept returns false between changes"
        (not (Unified.accept_chunk ~pos:at view));
      let view = make old edited in
      let head = Chunk.end_b (List.hd (chunks view)) in
      let selection = Editor_selection.single head in
      dispatch view (Transaction.spec ~selection ());
      check "reject uses the main head when position is omitted"
        (Unified.reject_chunk view);
      check "reject updates B and preserves A"
        (text (original view) = old
        && text (current view) = old
        && chunks view = []))
    cases;
  check "commands annotate accept and revert outcomes"
    (List.rev !saw = List.concat_map (fun _ -> [ "accept"; "revert" ]) cases)

let inline_presentation () =
  let make old edited =
    editor
      ~unified:
        (Unified.unified_merge_view ~allow_inline_diffs:true
           ~original:(string old) ())
      edited
  in
  let view = make "alpha 😀 blue words" "alpha 😀 BLUE words" in
  let config = Option.get (Editor_state.facet (state view) Merge.config) in
  let override = Option.get config.override_chunk in
  let inline = Option.get (override (state view) (List.hd (chunks view))) in
  let segment =
    List.find_map
      (fun range ->
        let value = Decoration.range_value range in
        Option.bind (Decoration.widget_of value) Unified.inline_deletion
        |> Option.map (fun text ->
            (Decoration.range_from range, Utf16.to_utf8 text)))
      inline.decorations
  in
  check "inline deletion text and UTF-16 offset" (segment = Some (9, "blue"));
  check "inline gutter is set" (List.length inline.gutter = 1);
  let block = deletion view in
  check "inline substitution retains a controls-only block"
    (block.controls && block.lines_before = [] && Option.is_none block.hidden);
  let view = make "short" "longer" in
  check "large replacement displays a block body"
    (List.map line_text (deletion view).lines_before = [ "short" ])

let highlight_and_controls () =
  let classes = [ "syntax"; "cm-deletedText" ] in
  let style _ = Some "syntax" in
  let extensions =
    [
      Language.Support.extension (Codemirror_ml_lang_json.json ());
      Facet.of_ Unified.deletion_highlighter style;
    ]
  in
  let control action callback =
    let label =
      match action with Unified.Accept -> "Apply" | Reject -> "Undo"
    in
    Unified.Element
      {
        tag = "button";
        attributes = [];
        children = [ Text (Utf16.of_utf8 label) ];
        on_press = Some callback;
      }
  in
  let make ?(syntax_highlight_deletions = true) ?(highlight_changes = true)
      ?(merge_controls = Unified.Show) old edited =
    editor ~extensions
      ~unified:
        (Unified.unified_merge_view ~original:(string old)
           ~syntax_highlight_deletions ~highlight_changes ~merge_controls
           ~syntax_highlight_deletions_max_length:1 ())
      edited
  in
  let view = make ~merge_controls:(Custom control) "123" "456" in
  let rendered = deletion view in
  let spans = List.concat rendered.lines_before in
  check "active parser classes combine with changed-text marking"
    (List.exists
       (fun (segment : Unified.segment) ->
         segment.classes = String.concat " " classes)
       spans);
  let renderer = Option.get (Unified.control_renderer (state view)) in
  (match
     renderer Unified.Accept (fun () -> ignore (Unified.accept_chunk view))
   with
  | Element { on_press = Some press; children = [ Text label ]; _ } ->
      check "custom accept label" (Utf16.to_utf8 label = "Apply");
      press ()
  | _ -> failwith "typed custom accept control");
  check "custom action dispatches accept" (text (original view) = "456");
  let view =
    make ~syntax_highlight_deletions:false ~highlight_changes:false
      ~merge_controls:Hide "123" "456"
  in
  let rendered = deletion view in
  check "all display options can be disabled"
    ((not rendered.controls)
    && List.for_all
         (fun (segment : Unified.segment) -> segment.classes = "")
         (List.concat rendered.lines_before));
  let old = "[" ^ String.make 3000 ' ' ^ "123]" in
  let view = make old "[]" in
  check "syntax cutoff uses the raw chunk length"
    (List.for_all
       (fun (segment : Unified.segment) ->
         not (List.mem "syntax" (String.split_on_char ' ' segment.classes)))
       (List.concat (deletion view).lines_before))

let truncated_deletion () =
  let lines = List.init 2002 (fun i -> Printf.sprintf "gone%04d" i) in
  let original = String.concat "\n" (lines @ [ "anchor" ]) in
  let view =
    editor
      ~unified:
        (Unified.unified_merge_view ~deleted_chunk_max_lines:2
           ~original:(string original) ())
      "anchor"
  in
  let block = deletion view in
  let count, reveal = Option.get block.hidden in
  check "pinned threshold keeps one thousand lines at either edge"
    (List.length block.lines_before = 1000
    && List.length block.lines_after = 1000);
  check "expander label uses the pinned line difference" (count = 3);
  check "edge and hidden lines keep their text in source order"
    (line_text (List.hd block.lines_before) = "gone0000"
    && line_text (List.hd block.lines_after) = "gone1002"
    && List.map line_text (reveal ()) = [ "gone1000"; "gone1001" ])

let relative_widget_reuse () =
  let context = String.make 2200 'x' in
  let a = "head\n" ^ context ^ "\nold tail"
  and b = "head\n" ^ context ^ "\nnew tail" in
  let view =
    editor ~unified:(Unified.unified_merge_view ~original:(string a) ()) b
  in
  let pos, widget = List.hd (deletion_widgets view) in
  let update =
    let a = original view in
    Change_set.of_spec ~length:(Text.length a) (edit 0 0 "a\n")
    |> Unified.original_doc_change_effect (state view)
  in
  dispatch view
    (Transaction.spec ~changes:(edit 0 0 "😀\n") ~effects:[ update ] ());
  let moved_pos, moved = List.hd (List.rev (deletion_widgets view)) in
  check "mapped chunk shares its active deletion widget"
    (moved_pos = pos + 3 && Decoration.Widget.equal widget moved);
  let block = Option.get (Unified.deletion ~view widget) in
  check "reused widget resolves against the moved original"
    (List.map line_text block.lines_before = [ "old tail" ])

let ui_cases =
  [
    ("Unified combines original and editor updates", original_and_joint_updates);
    ( "Unified accepts and rejects at chunk selection boundaries",
      command_outcomes );
    ( "Unified chooses inline or block deletion presentation",
      inline_presentation );
    ( "Unified highlights deletions and configures custom controls",
      highlight_and_controls );
    ("Unified reveals truncated deletion lines on demand", truncated_deletion);
    ( "Unified reuses a deletion widget across UTF-16 coordinate shifts",
      relative_widget_reuse );
  ]

let () = List.iter (fun (_, run) -> run ()) ui_cases
