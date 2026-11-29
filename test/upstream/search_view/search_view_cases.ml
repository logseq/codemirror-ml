(* Behavioral cases for search.ts and selection-match.ts at d1153bef3f36.
   Copyright (C) 2018-2022 Marijn Haverbeke and others. MIT licensed. *)

open Codemirror_ml_state
open Codemirror_ml_view
module Search = Codemirror_ml_search.Search_view
module Query = Codemirror_ml_search.Search_core
module Search_text = Codemirror_ml_search.Search_text
module E = Editor_view
module H = View_host
module Ext = Codemirror_ml_state.Extension

let utf16 = Utf16.of_utf8

let expect description expected actual =
  if expected <> actual then failwith description

type focus = Editor | Panel of string * string

type harness = {
  view : E.t;
  focus : focus ref;
  selected_fields : string list ref;
  announcements : string list list ref;
  last_render : H.render option ref;
  top : float ref;
}

let state harness = E.state harness.view

let fixture ?selection ?(extensions = []) doc =
  let focus = ref Editor and selected_fields = ref [] in
  let announcements = ref [] and last_render = ref None and top = ref 0. in
  let host =
    {
      H.inert with
      keymap_platform = Keymap.Linux;
      has_focus = (fun () -> !focus = Editor);
      focus = (fun () -> focus := Editor);
      panel_has_focus =
        (fun ~field id ->
          match !focus with
          | Editor -> false
          | Panel (panel, control) ->
              panel = id && Option.fold ~none:true ~some:(( = ) control) field);
      focus_panel =
        (fun id ({ field; select } : Panel_ui.focus) ->
          focus := Panel (id, field);
          if select then selected_fields := field :: !selected_fields);
      announce =
        (fun messages ->
          announcements := List.map Utf16.to_utf8 messages :: !announcements);
      render =
        (fun render ->
          last_render := Some render;
          true);
      read_layout =
        (fun () ->
          Some
            {
              viewport = { left = 0.; right = 200.; top = 0.; bottom = 100. };
              document_origin = { x = 0.; y = -. !top };
              scale = { x = 1.; y = 1. };
              content_width = 200.;
              content_height = 10000.;
              editor_size = { x = 200.; y = 100. };
              padding_top = 0.;
              padding_bottom = 0.;
              scroll_offset = !top;
              scrolled_to_bottom = false;
              line_height = 14.;
              char_width = 7.;
              text_height = 14.;
              wrapping = false;
              direction = Left_to_right;
            });
    }
  in
  let extensions =
    Ext.group
      (Facet.of_ Editor_state.allow_multiple_selections true
      :: Facet.of_ E.keymap Search.search_keymap
      :: extensions)
  in
  let view =
    E.create ~host ?selection ~extensions
      ~doc:(Change_set.String (utf16 doc))
      ~report_exception:(fun context exn ->
        failwith (context ^ ": " ^ Printexc.to_string exn))
      ()
  in
  { view; focus; selected_fields; announcements; last_render; top }

let only_panel harness =
  match E.current_panels harness.view with
  | [ panel ] -> panel
  | _ -> failwith "expected one Search panel"

let panel_event harness event = (only_panel harness).on_event event

let field_value harness field =
  List.find_map
    (function
      | (Panel_ui.Text { name; value; _ } | Panel_ui.Commit_text { name; value; _ })
        when name = field ->
          Some (Utf16.to_utf8 value)
      | _ -> None)
    (only_panel harness).controls

let dispatch harness spec =
  Result.get_ok (E.dispatch_specs harness.view [ spec ])

let set_query harness query =
  dispatch harness
    (Transaction.spec
       ~effects:[ State_effect.of_ Search.set_search_query query ]
       ())

let key ?(shift = false) ?(ctrl = false) name : Keymap.event =
  {
    key = Keymap.key_of_name name;
    modifiers = { Keymap.no_modifiers with shift; ctrl };
    base_key = None;
    shifted_key = None;
    is_modifier = false;
  }

let doc harness = Utf16.to_utf8 (Editor_state.slice_doc (state harness) ())
let positions range = (Selection_range.from range, Selection_range.to_ range)

let main harness =
  positions (Editor_selection.main (Editor_state.selection (state harness)))

let mark_ranges harness =
  let render = Option.get !(harness.last_render) in
  List.concat_map
    (fun set ->
      let cursor = Range_set.iter (Decoration.indexed_ranges set) in
      let rec collect result =
        match Range_set.Cursor.current cursor with
        | None -> List.rev result
        | Some { from; to_; value } ->
            Range_set.Cursor.next cursor;
            let class_name =
              List.assoc_opt "class"
                (Decoration.attributes (Range_value.payload value))
            in
            collect
              (match class_name with
              | None -> result
              | Some class_name -> (from, to_, class_name) :: result)
      in
      collect [])
    render.decorations

let open_commit_and_close () =
  let focused_at_update = ref false in
  let listener =
    Facet.of_ E.update_listener (fun update ->
        if Search.search_panel_open (View_update.state update) then
          focused_at_update :=
            E.panel_has_focus ~field:"search" (View_update.view update) "search")
  in
  let harness = fixture ~extensions:[ listener ] "one two ONE" in
  expect "find without state opens" true
    (E.handle_keydown harness.view (key "F3")).handled;
  expect "opened search state" true (Search.search_panel_open (state harness));
  expect "default panel selects main input" [ "search" ]
    !(harness.selected_fields);
  expect "mount selects before update listeners" true !focused_at_update;
  expect "opening inserts an empty query" (Some "")
    (field_value harness "search");
  expect "commit typed query" true
    (panel_event harness (Text_changed ("search", utf16 "one")));
  expect "commit checkbox" true (panel_event harness (Checked ("case", true)));
  expect "case-sensitive marks"
    [ (0, 3, "cm-searchMatch") ]
    (mark_ranges harness);
  set_query harness (Search.query ~regexp:true (utf16 "TWO"));
  expect "external query updates displayed text" (Some "TWO")
    (field_value harness "search");
  expect "control keeps focus after update"
    (Panel ("search", "search"))
    !(harness.focus);
  expect "scoped Escape closes" true
    (E.run_scope_handlers ~scope:"search-panel" harness.view (key "Escape"))
      .prevent_default;
  expect "close restores editor focus" Editor !(harness.focus);
  expect "close clears marks" [] (mark_ranges harness);
  expect "close preserves query" true
    (Search.get_search_query (state harness)).regexp;
  expect "close on closed panel declines" false
    (Search.close_search_panel harness.view);
  let legacy =
    fixture ~extensions:[ Codemirror_ml_search.Search_state.search () ] "one"
  in
  set_query legacy (Search.query (utf16 "one"));
  expect "standalone Search State can open its View" true
    (Search.open_search_panel legacy.view);
  expect "legacy query survives View activation" (Some "one")
    (field_value legacy "search")

let commands_and_effects () =
  let scroll_key = State_effect.define () in
  let scrolled = ref [] in
  let changed = ref [] in
  let config =
    Search.configure ~top:true
      ~scroll_to_match:(fun range view ->
        let old_doc =
          Editor_state.slice_doc (E.state view) () |> Utf16.to_utf8
        in
        scrolled := (positions range, old_doc) :: !scrolled;
        State_effect.of_ scroll_key (positions range))
      ()
  in
  let listener =
    Facet.of_ E.update_listener (fun update ->
        changed := View_update.transactions update @ !changed)
  in
  let harness =
    fixture ~extensions:[ Search.search ~config (); listener ] "foo x foo\nfoo"
  in
  set_query harness (Search.query ~replace:(utf16 "XXXX") (utf16 "foo"));
  expect "open preinstalled search" true (Search.open_search_panel harness.view);
  expect "configured placement" true (only_panel harness).top;
  expect "search input Enter" true
    (panel_event harness (Key (Some "search", key "Enter")));
  expect "first match selected" (0, 3) (main harness);
  expect "selected-match class"
    [
      (0, 3, "cm-searchMatch cm-searchMatch-selected");
      (6, 9, "cm-searchMatch");
      (10, 13, "cm-searchMatch");
    ]
    (mark_ranges harness);
  expect "search input Shift-Enter" true
    (panel_event harness (Key (Some "search", key ~shift:true "Enter")));
  expect "previous wraps" (10, 13) (main harness);
  expect "scoped Mod-g is handled" true
    (E.run_scope_handlers ~scope:"search-panel" harness.view
       (key ~ctrl:true "g"))
      .handled;
  expect "next wraps" (0, 3) (main harness);
  expect "replace input Enter" true
    (panel_event harness (Key (Some "replace", key "Enter")));
  expect "replace changes document" "XXXX x foo\nfoo" (doc harness);
  expect "replacement selects mapped next match" (7, 10) (main harness);
  expect "custom scroll takes mapped selection and original state"
    ((7, 10), "foo x foo\nfoo")
    (List.hd !scrolled);
  let transaction = List.hd !changed in
  expect "replace event" true
    (Transaction.is_user_event transaction "input.replace");
  expect "custom scroll effect"
    [ (7, 10) ]
    (List.filter_map
       (State_effect.get scroll_key)
       (Transaction.effects transaction));
  expect "replace and match announcements in order"
    [ "replaced match on line 1."; "current match. foo x foo on line 1." ]
    (List.hd !(harness.announcements));
  expect "replace-all button" true (panel_event harness (Click "replaceAll"));
  expect "replace-all text" "XXXX x XXXX\nXXXX" (doc harness);
  expect "replace-all announcement" [ "replaced 2 matches." ]
    (List.hd !(harness.announcements));
  expect "replace all without matches declines" false
    (Search.replace_all harness.view);
  set_query harness (Search.query (utf16 "XXXX"));
  expect "select all button" true (panel_event harness (Click "select"));
  expect "select all match ranges"
    [ (0, 4); (7, 11); (12, 16) ]
    (List.map positions
       (Editor_selection.ranges (Editor_state.selection (state harness))));
  expect "select all user event" true
    (Transaction.is_user_event (List.hd !changed) "select.search.matches")

let custom_panel_and_read_only () =
  let mounts = ref 0 in
  let config =
    Search.configure ~case_sensitive:true ~literal:true
      ~create_panel:(fun view ->
        incr mounts;
        fun () ->
          let query = Search.get_search_query (E.state view) in
          {
            Panel_ui.id = "custom";
            class_name = "custom-search";
            position = 10;
            top = false;
            scope = None;
            controls =
              [
                Panel_ui.Text
                  {
                    name = "custom-field";
                    value = Search_text.to_utf16 query.search;
                    label = "Search";
                    main = true;
                  };
              ];
            on_event = (fun _ -> false);
          })
      ()
  in
  let harness =
    fixture "a\nb"
      ~selection:(Editor_selection.single ~head:3 0)
      ~extensions:[ Search.search ~config () ]
  in
  expect "opens custom Search panel" true
    (Search.open_search_panel harness.view);
  expect "custom panel controls its initial focus" Editor !(harness.focus);
  expect "literal default selects multiline text" (Some "a\nb")
    (field_value harness "custom-field");
  expect "config defaults case sensitive" true
    (Search.get_search_query (state harness)).case_sensitive;
  expect "reopening focuses custom main field" true
    (Search.open_search_panel harness.view);
  expect "custom field selected" [ "custom-field" ] !(harness.selected_fields);
  set_query harness (Search.query (utf16 "external"));
  expect "custom panel uses the live query" (Some "external")
    (field_value harness "custom-field");
  expect "custom panel instance is retained through updates" 1 !mounts;
  let read_only =
    fixture "foo"
      ~extensions:
        [ Facet.of_ Editor_state.read_only_facet true; Search.search () ]
  in
  set_query read_only (Search.query (utf16 "foo"));
  expect "read-only opens" true (Search.open_search_panel read_only.view);
  expect "read-only panel has no replacement input" None
    (field_value read_only "replace");
  expect "read-only replace next declines" false
    (Search.replace_next read_only.view);
  expect "read-only replace all declines" false
    (Search.replace_all read_only.view)

let visible_and_selection_highlights () =
  let doc = String.concat "" (List.init 500 (fun _ -> "foo bar\n")) in
  let queried = ref [] in
  let harness = fixture ~extensions:[ Search.search () ] doc in
  E.measure harness.view;
  set_query harness
    (Search.query (utf16 "foo") ~test:(fun _ _ span ->
         queried :=
           (span.Search_text.from, E.visible_ranges harness.view) :: !queried;
         true));
  expect "open enables bounded search highlighting" true
    (Search.open_search_panel harness.view);
  let visible_bounds () =
    match E.visible_ranges harness.view with
    | [ range ] -> range
    | _ -> failwith "expected one visible window"
  in
  let check_window () =
    let in_window (from, ranges) =
      List.exists
        (fun (bounds : H.range) ->
          from >= bounds.from - 3 && from < bounds.to_ + 3)
        ranges
    in
    expect "inspect only the active visible ranges and literal margin" true
      (!queried <> [] && List.for_all in_window !queried);
    let bounds = visible_bounds () in
    expect "final marks stay within the final visible ranges and literal margin"
      true
      (List.for_all
         (fun (from, _, _) -> in_window (from, [ bounds ]))
         (mark_ranges harness))
  in
  check_window ();
  queried := [];
  harness.top := 3000.;
  E.measure harness.view;
  expect "viewport moved" true ((visible_bounds ()).from > 1000);
  check_window ();
  let highlights =
    Search.highlight_selection_matches ~highlight_word_around_cursor:true
      ~max_matches:2 ()
  in
  let selection = fixture "one onetwo one" ~extensions:[ highlights ] in
  expect "whole words under cursor"
    [
      (0, 3, "cm-selectionMatch cm-selectionMatch-main");
      (11, 14, "cm-selectionMatch");
    ]
    (mark_ranges selection);
  dispatch selection
    (Transaction.spec ~selection:(Editor_selection.single ~head:3 0) ());
  expect "explicit partial-word mode highlights other occurrences"
    [ (4, 7, "cm-selectionMatch"); (11, 14, "cm-selectionMatch") ]
    (mark_ranges selection);
  let limited =
    fixture "one one one"
      ~extensions:
        [ highlights; Search.highlight_selection_matches ~max_matches:1 () ]
  in
  expect "merged maximum drops all decorations on overflow" []
    (mark_ranges limited);
  expect "Mod-d expands cursor to word" true
    (E.handle_keydown limited.view (key ~ctrl:true "d")).handled;
  expect "Mod-d selects the next occurrence" true
    (E.handle_keydown limited.view (key ~ctrl:true "d")).handled;
  expect "Mod-d retains original main selection" (0, 3) (main limited);
  let scroll = Option.get (E.scroll_target limited.view) in
  expect "occurrence scroll targets the new range's end" (7, 7)
    (positions scroll.range)

let () =
  open_commit_and_close ();
  commands_and_effects ();
  custom_panel_and_read_only ();
  visible_and_selection_highlights ();
  print_endline
    "Search View: panel, command/effect, and visible highlight cases passed"
