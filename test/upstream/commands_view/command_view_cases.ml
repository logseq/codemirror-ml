open Codemirror_ml_state
open Codemirror_ml_commands
open Codemirror_ml_view
module View = Editor_view
module Host = View_host
module Fixtures = Webtest_commands_cases

let check message value = if not value then failwith message
let width = 7.25
let line_height = 14.

let host ?(rtl = false) ?(platform = Keymap.Other) ?(scroller_height = 300.)
    ?(window_height = 500.) ?(now_ms = fun () -> 0.) ?(announce = fun _ -> ())
    state =
  let doc = ref (Editor_state.doc state) in
  let height () = line_height *. float_of_int (Text.lines !doc) in
  let rect height : Host.rect =
    { left = 0.; top = 0.; right = 300.; bottom = height }
  in
  let caret_rect ~assoc:_ pos : Host.rect option =
    let line = Text.line_bounds_at !doc pos in
    let left = float_of_int (pos - line.from) *. width in
    let top = float_of_int (line.number - 1) *. line_height in
    Some { left; right = left; top; bottom = top +. line_height }
  in
  let hit_test ~precise:_ (point : Host.point) : Host.hit option =
    let n = 1 + int_of_float (Float.floor (point.y /. line_height)) in
    if n < 1 || n > Text.lines !doc then None
    else
      let line = Text.line_bounds !doc n in
      let column = max 0 (int_of_float (Float.round (point.x /. width))) in
      let pos = min line.to_ (line.from + column) in
      Some { pos; assoc = (if pos = line.from then 1 else -1) }
  in
  let read_layout () : Host.layout option =
    Some
      {
        viewport = rect scroller_height;
        document_origin = { x = 0.; y = 0. };
        scale = { x = 1.; y = 1. };
        content_width = 300.;
        content_height = height ();
        editor_size = { x = 300.; y = scroller_height };
        padding_top = 0.;
        padding_bottom = 0.;
        scroll_offset = 0.;
        scrolled_to_bottom = false;
        line_height;
        char_width = width;
        text_height = line_height;
        wrapping = false;
        direction = (if rtl then Right_to_left else Left_to_right);
      }
  in
  let motion_geometry () : Host.motion_geometry option =
    Some
      {
        editor_rect = rect scroller_height;
        content_rect = rect (height ());
        scroll_rect = rect scroller_height;
        scroll_client_height = scroller_height;
        scroll_height = height ();
        window_inner_height = window_height;
      }
  in
  {
    Host.inert with
    keymap_platform = platform;
    now_ms;
    announce;
    read_layout;
    motion_geometry;
    caret_rect;
    hit_test;
    set_event_names = (fun _ -> ());
    render =
      (fun (request : Host.render) ->
        doc := Editor_state.doc request.state;
        true);
  }

let fixtures () =
  List.iter
    (fun (_, ({ suite; title; commands; assertions } : Fixtures.case)) ->
      List.iter
        (fun ({ options; after; _ } as assertion : Fixtures.assertion) ->
          let supported =
            List.for_all
              (function Fixtures.Dash_word_char | Rtl -> true | _ -> false)
              options
          in
          if supported && title <> "stops on CJK word boundaries" then (
            let state = Fixtures.state assertion in
            let view =
              View.create ~state
                ~host:(host ~rtl:(List.mem Fixtures.Rtl options) state)
                ()
            in
            List.iter
              (fun command -> ignore (Command_view.find command view))
              commands;
            let actual = Fixtures.selection_string (View.state view) in
            ignore (View.destroy view);
            check
              (Printf.sprintf "%s / %s\nexpected %S\nactual   %S" suite title
                 after actual)
              (after = actual)))
        assertions)
    Fixtures.cases

let create_state ?(extensions = []) ?(head = 0) text =
  Editor_state.create
    ~doc:(Change_set.String (Utf16.of_utf8 text))
    ~extensions:(Codemirror_ml_state.Extension.group extensions)
    ~selection:(Editor_selection.single head)
    ()

let main view = Editor_selection.main (Editor_state.selection (View.state view))

let text view =
  Text.to_string (Editor_state.doc (View.state view)) |> Utf16.to_utf8

let dispatch view spec =
  check "transaction dispatched" (View.dispatch_specs view [ spec ] = Ok ())

let key ?(alt = false) ?(ctrl = false) ?(meta = false) ?(shift = false) name :
    Keymap.event =
  {
    key = Keymap.key_of_name name;
    modifiers = { alt; ctrl; meta; shift };
    base_key = None;
    shifted_key = None;
    is_modifier = false;
  }

let keymaps_and_history () =
  let keymap =
    Facet.of_ View.keymap
      (Command_view.default_keymap @ Command_view.history_keymap
      @ [ Command_view.indent_with_tab ])
  in
  let now = ref 0. in
  let state =
    create_state ~extensions:[ History.history (); keymap ] "  one\ntwo"
  in
  let view =
    View.create ~state
      ~host:(host ~platform:Linux ~now_ms:(fun () -> !now) state)
      ()
  in
  let press event = (View.handle_keydown view event).prevent_default in
  check "End runs the standard keymap"
    (press (key "End") && Selection_range.head (main view) = 5);
  check "Home first moves to indentation"
    (press (key "Home") && Selection_range.head (main view) = 2);
  check "Home next moves to logical line start"
    (press (key "Home") && Selection_range.head (main view) = 0);
  check "ArrowUp is cancelled at the document edge" (press (key "ArrowUp"));
  check "Default tab-focus binding toggles Tab passthrough"
    (press (key ~ctrl:true "m") && not (press (key "Tab")));
  check "Tab focus toggle can be turned off" (press (key ~ctrl:true "m"));
  check "Temporary tab focus allows Tab"
    (Command_view.temporarily_set_tab_focus_mode view && not (press (key "Tab")));
  now := 2_001.;
  check "Temporary tab focus expires, allowing the configured Tab binding"
    (press (key "Tab"));
  let after_tab = text view in
  check "Tab inserted indentation" (after_tab <> "  one\ntwo");
  check "History keymap undoes"
    (press (key ~ctrl:true "z") && text view = "  one\ntwo");
  check "Linux redo alias is active"
    (press (key ~ctrl:true ~shift:true "z") && text view = after_tab);
  let intent value =
    View.handle_event view (View_event.create View.history_input value)
  in
  check "Unrecognized input stays unhandled"
    (not (View.handle_event view (View_event.plain "beforeinput")));
  check "History intent undoes and cancels the native event"
    (intent `Undo && text view = "  one\ntwo");
  check "Empty history still cancels the native event"
    (intent `Undo && text view = "  one\ntwo");
  check "History intent redoes and cancels the native event"
    (intent `Redo && text view = after_tab);
  let readonly = Facet.of_ Editor_state.read_only_facet true in
  dispatch view
    (Transaction.spec
       ~effects:[ State_effect.of_ State_effect.append_config readonly ]
       ());
  check "Read-only History intent still cancels the native event"
    (intent `Undo && text view = after_tab);
  ignore (View.destroy view);
  let state = create_state ~extensions:[ keymap ] ~head:2 "abc" in
  let mac = View.create ~state ~host:(host ~platform:Mac state) () in
  check "Standard keymap includes macOS Emacs motions"
    ((View.handle_keydown mac (key ~ctrl:true "b")).prevent_default
    && Selection_range.head (main mac) = 1);
  check "Absent History extension leaves the input unhandled"
    (not (View.handle_event mac (View_event.create View.history_input `Undo)));
  ignore (View.destroy mac);
  let state =
    create_state
      ~extensions:[ Facet.of_ View.keymap Command_view.emacs_style_keymap ]
      "abc"
  in
  let emacs = View.create ~state ~host:(host ~platform:Other state) () in
  check "Standalone Emacs binding prevents default on a no-op"
    (View.handle_keydown emacs (key ~ctrl:true "b")).prevent_default;
  ignore (View.destroy emacs)

let deletion_and_page_motion () =
  let atomic =
    Decoration.set [ Decoration.range (Decoration.mark ()) ~from:1 ~to_:4 ]
    |> Decoration.indexed_ranges
  in
  let atomic =
    Facet.of_ View.atomic_ranges (fun view ->
        View.Atomic_ranges
          (if Text.length (Editor_state.doc (View.state view)) = 5 then atomic
           else Range_set.empty))
  in
  let notices = ref [] in
  let state = create_state ~extensions:[ atomic ] ~head:4 "XabcY" in
  let view =
    View.create ~state
      ~host:(host ~announce:(fun messages -> notices := messages) state)
      ()
  in
  check "Character deletion expands over atomic ranges"
    (Command_view.delete_char_backward view && text view = "XY");
  dispatch view
    (Transaction.spec ~selection:(Editor_selection.single ~head:2 0) ());
  check "Deleting a selection dispatches a localized accessibility message"
    (Command_view.delete_char_forward view
    && List.map Utf16.to_utf8 !notices = [ "Selection deleted" ]);
  ignore (View.destroy view);
  let state = create_state ~head:6 "abc\nabc\nabc\nabc\nabc\nabc\nabc\nabc" in
  let view = View.create ~state ~host:(host ~scroller_height:44. state) () in
  check "PageDown retains fractional goal column"
    (Command_view.cursor_page_down view
    && Selection_range.head (main view) = 18
    && Selection_range.goal_column_px (main view) = Some 14.5);
  check "PageDown retains the original screen-relative main caret offset"
    (match View.scroll_target view with
    | Some target -> target.y = Scroll_target.Start && target.y_margin = 14.
    | None -> false);
  ignore (View.destroy view)

let matching_bracket_handles () =
  let open Lezer_common in
  let module Language = Codemirror_ml_language.Language in
  let data = Language.define_language_facet () in
  let binding prop value = Node_type.Binding (Node_prop.bind prop value) in
  let tag id name prop matching =
    Node_type.define ~name
      ~props:
        [
          binding prop [ matching ];
          binding Language.bracket_matching_handle Tree.Syntax_node.first_child;
        ]
      id
  in
  let start_tag = tag 1 "StartTag" Node_prop.closed_by "EndTag" in
  let end_tag = tag 2 "EndTag" Node_prop.opened_by "StartTag" in
  let name = Node_type.define ~name:"TagName" 3 in
  let root =
    Node_type.define ~name:"Document" ~top:true
      ~props:[ binding Language.language_data_prop data ]
      4
  in
  let name = Tree.make name [||] ~length:1 in
  let opening = Tree.make start_tag [| (1, Tree.Node name) |] ~length:3 in
  let closing = Tree.make end_tag [| (2, Tree.Node name) |] ~length:4 in
  let tree =
    Tree.make root
      [| (0, Tree.Node opening); (5, Tree.Node closing) |]
      ~length:9
  in
  let parser =
    Parser.create (fun input _ _ ->
        Partial_parse.create
          ~parsed_pos:(fun () -> Input.length input)
          ~stop_at:(fun _ -> ())
          ~advance:(fun () -> Partial_parse.Done tree))
  in
  let state =
    create_state
      ~extensions:[ Language.extension (Language.create data parser) ]
      ~head:1 "<x>hi</x>"
  in
  let view = View.create ~state ~host:Host.inert () in
  let move = Command_view.find Command_descriptor.CursorMatchingBracket in
  check "Bracket movement uses both syntax node handles"
    (move view
    && Selection_range.head (main view) = 8
    && move view
    && Selection_range.head (main view) = 1);
  ignore (View.destroy view)

let () =
  fixtures ();
  keymaps_and_history ();
  deletion_and_page_motion ();
  matching_bracket_handles ()
