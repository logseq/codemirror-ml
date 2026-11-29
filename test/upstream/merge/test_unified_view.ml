(* Source-derived contracts from @codemirror/merge src/unified.ts at d206cc871bf9.
   The pinned revision has no unified view test fixtures. *)

open Codemirror_merge
module S = Codemirror_ml_state
module V = Codemirror_ml_view
module Editor = V.Editor_view
module Widget = Merge_widget
module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let check name condition = if not condition then failwith name
let string value = S.Change_set.String (S.Utf16.of_utf8 value)
let to_string doc = S.Text.to_string doc |> S.Utf16.to_utf8
let state view = Editor.state view
let doc view = S.Editor_state.doc (state view)
let original view = Unified.get_original_doc (state view)

let chunks view =
  match Merge_state.get_chunks (state view) with
  | Some (chunks, Some Merge_state.B) -> chunks
  | _ -> failwith "expected chunks for side B"

let edit from to_ value =
  S.Change_set.Edit { from; to_ = Some to_; insert = Some (string value) }

let original_edit view from to_ value =
  S.Change_set.of_spec
    ~length:(S.Text.length (original view))
    (edit from to_ value)
  |> Unified.original_doc_change_effect (state view)

let dispatch view spec =
  check "transaction dispatched" (Editor.dispatch_specs view [ spec ] = Ok ())

let create ?selection ?(extensions = S.Extension.empty) merge content =
  let viewport = ref None in
  let host =
    {
      V.View_host.inert with
      render =
        (fun input ->
          viewport := Some input;
          true);
    }
  in
  let view =
    Editor.create ~doc:(string content) ?selection ~host
      ~extensions:(S.Extension.group [ extensions; merge ])
      ()
  in
  (view, fun () -> Option.get !viewport)

let ranges render =
  List.concat_map
    (fun set ->
      let cursor = S.Range_set.iter (V.Decoration.indexed_ranges set) in
      let rec collect acc =
        match S.Range_set.Cursor.current cursor with
        | None -> List.rev acc
        | Some range ->
            S.Range_set.Cursor.next cursor;
            collect (range :: acc)
      in
      collect [])
    render.V.View_host.decorations

let widgets ~block render =
  List.filter_map
    (fun range ->
      let deco = S.Range_value.payload range.S.Range.value in
      if V.Decoration.is_block deco <> block then None
      else
        Option.bind (V.Decoration.widget_of deco) (fun widget ->
            Option.map
              (fun (node, gutter) -> (range.from, node, gutter))
              (Widget.describe widget)))
    (ranges render)

let element name = function
  | Widget.Element { tag; attributes; children; _ } when tag = name ->
      (attributes, children)
  | _ -> failwith ("expected element " ^ name)

let has_class name attributes =
  match List.assoc_opt "class" attributes with
  | Some classes -> List.mem name (String.split_on_char ' ' classes)
  | None -> false

let rec text_content = function
  | Widget.Text value -> S.Utf16.to_utf8 value
  | Widget.Element { children; _ } ->
      String.concat "" (List.map text_content children)
  | Widget.Reveal { placeholder; _ } -> text_content placeholder

let block render =
  match widgets ~block:true (render ()) with
  | [ (at, node, gutter) ] ->
      let attributes, children = element "div" node in
      check "deleted block class" (has_class "cm-deletedChunk" attributes);
      (at, children, gutter)
  | _ -> failwith "expected one deletion widget"

let simultaneous_updates () =
  let merge = Unified.unified_merge_view ~original:(string "a\rb\r\nb\nc") () in
  let view, _ = create merge "a\nb\nB\nc" in
  check "original string keeps lone CR"
    (S.Text.lines (original view) = 3
    && to_string (original view) = "a\rb\nb\nc");
  let update = original_edit view 0 3 "a\nb" in
  dispatch view
    (S.Transaction.spec ~effects:[ update ] ~changes:(edit 6 7 "C") ());
  check "both documents updated"
    (to_string (original view) = "a\nb\nb\nc"
    && to_string (doc view) = "a\nb\nB\nC");
  check "same-transaction updates match a full comparison"
    (chunks view = Chunk.build (original view) (doc view));
  let previous = chunks view in
  dispatch view (S.Transaction.spec ~selection:(S.Editor_selection.single 1) ());
  check "selection-only transaction retains chunks" (previous == chunks view)

let accepts_and_rejects () =
  let observed = ref [] in
  let extensions =
    S.Facet.of_ Editor.update_listener (fun update ->
        List.iter
          (fun tr ->
            observed :=
              S.Transaction.annotation tr S.Transaction.user_event :: !observed)
          (V.View_update.transactions update))
  in
  let merge =
    Unified.unified_merge_view ~original:(string "old\nanchor\nlast") ()
  in
  let view, _ =
    create ~extensions
      ~selection:(S.Editor_selection.single 3)
      merge "new\nanchor\nend"
  in
  check "cursor at the changed line end can accept" (Unified.accept_chunk view);
  check "accept changes the original and retains the separator"
    (to_string (original view) = "new\nanchor\nlast");
  check "explicit EOF can reject" (Unified.reject_chunk ~pos:14 view);
  check "reject changes the editor without adding a trailing separator"
    (to_string (doc view) = "new\nanchor\nlast");
  check "no remaining chunks"
    (chunks view = [] && not (Unified.accept_chunk view));
  check "command user events" (!observed = [ Some "revert"; Some "accept" ]);
  let extensions =
    S.Facet.of_ S.Editor_state.line_separator (S.Utf16.of_utf8 "|")
  in
  let merge = Unified.unified_merge_view ~original:(string "old\nanchor") () in
  let accepting, _ = create ~extensions merge "new|anchor" in
  check "accept uses the editor line break with original ChangeSet splitting"
    (Unified.accept_chunk accepting
    && S.Text.lines (original accepting) = 1
    && to_string (original accepting) = "new|anchor");
  let rejecting, _ = create ~extensions merge "new|anchor" in
  check "reject uses the editable state's separator"
    (Unified.reject_chunk rejecting
    && S.Text.lines (doc rejecting) = 2
    && to_string (doc rejecting) = "old\nanchor")

let custom_controls_at_mapped_positions () =
  let anchor = String.make 1200 'x' ^ "\n" in
  let renders = ref 0 in
  let render control action =
    incr renders;
    let label =
      match control with Unified.Accept -> "keep" | Reject -> "undo"
    in
    Widget.element ~on_mouse_down:action "button"
      [ Widget.Text (S.Utf16.of_utf8 label) ]
  in
  let merge =
    Unified.unified_merge_view ~merge_controls:(Custom render)
      ~original:(string (anchor ^ "old"))
      ()
  in
  let view, surface = create merge (anchor ^ "new") in
  check "widget construction is deferred until the host asks" (!renders = 0);
  let initial, children, gutter = block surface in
  check "deletion widget marker" (gutter = Some "cm-deletedLineGutter");
  let controls = snd (element "div" (List.hd children)) in
  let action =
    match controls with
    | (Widget.Element { on_mouse_down = Some action; _ } as accept)
      :: [ reject ] ->
        check "custom controls are ordered"
          (text_content accept = "keep" && text_content reject = "undo");
        action
    | _ -> failwith "missing custom accept action"
  in
  let prefix = "prefix\n" in
  dispatch view
    (S.Transaction.spec ~changes:(edit 0 0 prefix)
       ~effects:[ original_edit view 0 0 prefix ]
       ());
  let mapped, _, _ = block surface in
  check "the unchanged deletion widget follows both edits"
    (mapped = initial + String.length prefix && !renders = 2);
  check "the retained control operates at its current position"
    (action view ~pos:mapped);
  check "the mapped action accepts the shifted hunk"
    (S.Text.equal (doc view) (original view) && chunks view = [])

let inline_display () =
  let merge =
    Unified.unified_merge_view ~allow_inline_diffs:true ~merge_controls:Hide
      ~original:(string "before old and a longer ending")
      ()
  in
  let view, surface = create merge "before new and a longer ending" in
  let _, controls_or_body, _ = block surface in
  check "inline hunk renders no block body" (controls_or_body = []);
  let node =
    match widgets ~block:false (surface ()) with
    | [ (7, node, _) ] -> node
    | _ -> failwith "inline deleted text at the replacement"
  in
  let attrs, _ = element "del" node in
  check "inline deletion keeps its text"
    (has_class "cm-deletedText" attrs && text_content node = "old");
  let gutter = Option.get (Merge_deco.gutter view) in
  let item =
    Option.get (S.Range_set.Cursor.current (S.Range_set.iter gutter))
  in
  check "inline gutter is marked"
    ((S.Range_value.payload item.value).V.Gutter.element_class
   = "cm-inlineChangedLineGutter")

let long_deletion () =
  let removed =
    List.init 2011 (fun i -> Printf.sprintf "removed %04d" (i + 1))
  in
  let merge =
    Unified.unified_merge_view ~deleted_chunk_max_lines:1 ~merge_controls:Hide
      ~gutter:false
      ~original:
        (string (String.concat "\n" ("anchor" :: (removed @ [ "tail" ]))))
      ()
  in
  let _, surface = create merge "anchor\ntail" in
  let at, body, gutter = block surface in
  check "nonzero block start and disabled gutter" (at = 7 && gutter = None);
  check "fixed line limit renders 1000 lines on each side of the expander"
    (List.length body = 2001
    && text_content (List.nth body 999) = "removed 1000"
    && text_content (List.nth body 1001) = "removed 1012");
  match List.nth body 1000 with
  | Widget.Reveal { placeholder; content } -> (
      check "upstream expander label"
        (text_content placeholder = "12 more lines");
      match content () with
      | [ wrapper ] ->
          check "expansion renders the exact omitted lines"
            (List.map text_content (snd (element "div" wrapper))
            = List.filteri (fun i _ -> i >= 1000 && i < 1011) removed)
      | _ -> failwith "missing expanded deletion")
  | _ -> failwith "missing large deletion expander"

let syntax_highlighting () =
  let open Lezer_common in
  let data = Language.define_language_facet () in
  let tag = Highlight.Tags.keyword in
  let props = Result.get_ok (Highlight.style_tags [ ("Token", [ tag ]) ]) in
  let node = Node_type.define ~name:"Token" ~props:[ Source props ] 2 in
  let root =
    Node_type.define ~name:"Doc" ~top:true
      ~props:[ Binding (Node_prop.bind Language.language_data_prop data) ]
      1
  in
  let parser =
    Parser.create (fun input _ _ ->
        let length = Input.length input in
        Partial_parse.create
          ~parsed_pos:(fun () -> length)
          ~stop_at:(fun _ -> ())
          ~advance:(fun () ->
            Partial_parse.Done
              (Tree.make root
                 [| (0, Tree.Node (Tree.make node [||] ~length)) |]
                 ~length)))
  in
  let extensions =
    S.Extension.group
      [
        Language.extension (Language.create data parser);
        S.Facet.of_ Unified.deletion_highlighter (fun tags ->
            if List.exists (Highlight.Tag.equal tag) tags then Some "token"
            else None);
      ]
  in
  let highlight ?syntax_highlight_deletions ~limit length =
    let merge =
      Unified.unified_merge_view ?syntax_highlight_deletions
        ~merge_controls:Hide ~syntax_highlight_deletions_max_length:limit
        ~original:(string (String.make length 'x'))
        ()
    in
    let _, surface = create ~extensions merge "" in
    let _, children, _ = block surface in
    match children with
    | [ line ] -> (
        match snd (element "del" (List.hd (snd (element "div" line)))) with
        | [ Widget.Element { tag = "span"; attributes; _ } ] ->
            has_class "cm-deletedText" attributes
            && has_class "token" attributes
        | _ -> false)
    | _ -> failwith "expected one highlighted deletion line"
  in
  check "deleted changes and syntax coexist at an effective length of 3000"
    (highlight ~limit:1 2999);
  check "length beyond 3000 disables syntax despite a larger configured limit"
    (not (highlight ~limit:4000 3000));
  check "config can turn deleted syntax highlighting off"
    (not (highlight ~syntax_highlight_deletions:false ~limit:4000 2999))

let run () =
  simultaneous_updates ();
  accepts_and_rejects ();
  custom_controls_at_mapped_positions ();
  inline_display ();
  long_deletion ();
  syntax_highlighting ();
  print_endline "merge unified view: 6 source-derived cases passed"
