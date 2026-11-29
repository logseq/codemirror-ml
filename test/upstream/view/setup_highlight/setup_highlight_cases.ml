module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Host = View.View_host
module Tile = View.Tile
module Widget = View.Decoration.Widget

let utf16 = State.Utf16.of_utf8
let check message condition = if not condition then failwith message

let dispatch view spec =
  match Editor.dispatch_specs view [ spec ] with
  | Ok () -> ()
  | Error _ -> failwith "highlight update"

let highlight_fixture () =
  let next = ref 0 in
  let node _ =
    incr next;
    !next
  in
  let doc_view =
    View.Doc_view.create ~root:0
      {
        key = Fun.id;
        create_node = node;
        update_node = (fun _ _ -> ());
        set_children = (fun _ _ -> ());
        mount_widget = (fun ~block:_ -> node);
        update_widget = (fun _ ~previous:_ _ -> false);
        destroy_widget = (fun _ _ -> ());
      }
  in
  let host =
    {
      Host.inert with
      render =
        (fun request ->
          View.Doc_view.update doc_view
            ?changes:(Option.map State.Change_set.desc request.changes)
            ~doc:(State.Editor_state.doc request.state)
            ~ranges:(Host.tile_ranges request)
            ~decorations:(Host.tile_decorations request)
            ?allow_block:request.allow_block ();
          true);
    }
  in
  (host, doc_view)

let rec collect project tiles =
  List.concat_map
    (fun tile ->
      Option.to_list (project tile) @ collect project (Tile.children tile))
    tiles

let active_lines tile =
  match Tile.content tile with
  | Line attrs when List.mem ("class", "cm-line cm-activeLine") attrs ->
      Some (Tile.from tile)
  | _ -> None

let special_chars tile =
  match Tile.content tile with
  | Widget { value = Some widget; _ } ->
      let attrs = Option.value ~default:[] (Widget.attributes widget) in
      if List.assoc_opt "class" attrs = Some "cm-specialChar" then
        Some
          ( Tile.from tile,
            Tile.to_ tile,
            Option.map State.Utf16.to_utf8 (Widget.text widget),
            List.assoc_opt "aria-label" attrs,
            List.assoc_opt "title" attrs )
      else None
  | _ -> None

let char from text description =
  (from, from + 1, Some text, Some description, Some description)

let () =
  let module Setup = View.Setup_highlight in
  let host, doc_view = highlight_fixture () in
  (* The surrogate pair shifts the control character to UTF-16 offset 2.
     Tab and ZWNJ are outside the default set. Structural LF is not replaced. *)
  let doc = "😀\x00\t\xE2\x80\x8C\na\xE2\x80\x8Bb\nc" in
  let selection =
    State.Editor_selection.create
      [
        State.Selection_range.range ~anchor:1 6;
        State.Selection_range.cursor 8;
        State.Selection_range.cursor 10;
      ]
  in
  let features = State.Compartment.create () in
  let extensions =
    State.Extension.group
      [
        State.Facet.of_ State.Editor_state.allow_multiple_selections true;
        State.Facet.of_ State.Editor_state.phrases
          [ ("Control character", "Control") ];
        State.Compartment.of_ features
          (State.Extension.group
             [
               Setup.highlight_special_chars (); Setup.highlight_active_line ();
             ]);
      ]
  in
  let view =
    Editor.create ~host ~selection ~extensions
      ~doc:(State.Change_set.String (utf16 doc))
      ()
  in
  let get project = collect project (View.Doc_view.tiles doc_view) in
  check "selection heads and one class per line" (get active_lines = [ 6; 10 ]);
  check "default replacements, UTF-16 bounds, and localized labels"
    (get special_chars
    = [ char 2 "␀" "Control null"; char 7 "•" "Control zero width space" ]);
  check "highlighting does not change the document"
    (State.Utf16.equal
       (State.Text.to_string (State.Editor_state.doc (Editor.state view)))
       (utf16 doc));
  let changes : State.Change_set.spec =
    Specs
      [
        Edit { from = 2; to_ = Some 3; insert = Some (String (utf16 "x")) };
        Edit { from = 7; to_ = None; insert = Some (String (utf16 "\x07")) };
      ]
  in
  dispatch view
    (State.Transaction.spec ~changes
       ~selection:(State.Editor_selection.single 0)
       ());
  check "selection updates repaint the previous and current line"
    (get active_lines = [ 0 ]);
  check
    "incremental replacement keeps shifted matches and sees inserted controls"
    (get special_chars
    = [ char 7 "␇" "Control bell"; char 8 "•" "Control zero width space" ]);
  dispatch view
    (State.Transaction.spec
       ~effects:[ State.Compartment.reconfigure features State.Extension.empty ]
       ());
  check "removing the extensions clears their decorations"
    (get active_lines = [] && get special_chars = [])
