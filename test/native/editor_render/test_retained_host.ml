module Native = Codemirror_ml_native
module Host = Native.Retained_host
module Input = Native.Input
module G = Native.Geometry
module State = Codemirror_ml_state
module View = Codemirror_ml_view

let check condition message = if not condition then failwith message
let utf16 = State.Utf16.of_utf8
let doc text = State.Text.of_string (utf16 text)
let point x y : G.point = { x; y }
let bounds left top right bottom : G.rect = { left; top; right; bottom }
let run t = Host.run_frame t
let editor = Host.editor
let destroy t = check (View.Editor_view.destroy (editor t) = Ok ()) "destroy"
let surface t = (Host.host t).surface
let root t = (surface t).root Native.Surface.Content
let specs t specs = check (View.Editor_view.dispatch_specs (editor t) specs = Ok ()) "dispatch"

let layout_and_retention () =
  let utf = State.Utf16.of_code_units [| 97; 0xd83d; 0xde00; 0xd800; 98; 10; 99 |] in
  let t =
    Host.create ~bounds:(bounds 10. 20. 30. 120.) ~scale:(point 2. 1.)
      ~extensions:View.Editor_view.line_wrapping
      ~shaper:(Native.Layout_shaper.monospace ~advance:5. ~line_height:10.)
      ~doc:(State.Text.of_string utf) ~selection:(State.Editor_selection.single ~head:3 0) ()
  in
  run t;
  let view = editor t in
  let first = List.hd (Host.children t (root t)) in
  let rows = Option.get ((Host.host t).geometry.visual_rows first) in
  check (List.map (fun row -> row.G.range) rows = [ { G.from = 0; to_ = 3 }; { from = 3; to_ = 5 } ])
    "wrapped rows split on a full UTF-16 grapheme";
  let coords assoc = Option.get (View.Editor_view.coords_at_pos ~assoc view 3) in
  check ((coords (-1)).left = 30. && (coords (-1)).top = 20.) "before wrap caret";
  check ((coords 1).left = 10. && (coords 1).top = 30.) "after wrap caret";
  let c = Option.get (View.Editor_view.coords_for_char view 3) in
  check (c.left = 10. && c.right = 20. && c.top = 30.) "lone surrogate retains a full cell";
  check (View.Editor_view.pos_at_coords view { x = 27.; y = 24. } = Some 3) "scaled hit";
  check (Host.pixel_at (Host.snapshot t) (point 10. 20.) = Some Selection) "selection pixel";
  check (Host.pixel_at (Host.snapshot t) (point 15. 24.) = Some (Glyph { from = 0; to_ = 1 })) "glyph pixel";
  let id = Host.node_id t first in
  specs t [ State.Transaction.spec ~changes:(Edit { from = 6; to_ = Some 7; insert = Some (String (utf16 "Z")) }) () ];
  check (Host.node_id t (List.hd (Host.children t (root t))) = id) "unmodified line retained";
  Host.resize t ~bounds:(bounds 10. 20. 50. 120.);
  run t;
  let c = Option.get (View.Editor_view.coords_for_char view 3) in
  check (c.top = 20. && c.left = 30.) "resize recomputes the wrapped geometry";
  destroy t;
  check (Host.children t (root t) = [] && Host.snapshot t = []) "released scene"

let scrolling () =
  let t =
    Host.create ~bounds:(bounds 0. 0. 60. 40.)
      ~shaper:(Native.Layout_shaper.monospace ~advance:5. ~line_height:10.)
      ~doc:(State.Text.of_lines (List.init 2001 (fun i -> utf16 (if i = 2000 then "" else "abcdef")))) ()
  in
  run t;
  let view = editor t in
  check (List.length (Host.children t (root t)) < 300) "initial viewport is sparse";
  let bottom = 2000 * 7 in
  check (View.Editor_view.coords_at_pos view bottom = None) "unmounted caret has no location";
  specs t [ State.Transaction.spec ~selection:(State.Editor_selection.single bottom) () ];
  run t;
  let virtual_caret = Option.get (View.Editor_view.coords_at_pos view bottom) in
  check (virtual_caret.bottom = View.Editor_view.content_height view)
    "the gap ends at the mounted final empty line";
  let scroll = View.Editor_view.scroll_into_view ~y:End (State.Selection_range.cursor bottom) in
  specs t [ State.Transaction.spec ~effects:[scroll] () ];
  run t;
  let caret = Option.get (View.Editor_view.coords_at_pos view bottom) in
  check (caret.top >= 0. && caret.bottom <= 40.) "scroll target becomes visible";
  let moved = Host.scroll_by t (point 0. 1e10) in
  check (moved.y < 100.) "scrolling clamps at measured content end";
  run t;
  check ((Host.scroll_by t (point 0. 1.)).y = 0.) "at bottom scroll limit";
  check (List.length (Host.children t (root t)) < 300) "scroll keeps render window bounded";
  destroy t

let horizontal_line_gap () =
  let t = Host.create ~bounds:(bounds 0. 0. 110. 35.) ~scale:(point 2. 1.)
      ~shaper:(Native.Layout_shaper.monospace ~advance:5. ~line_height:10.)
      ~doc:(doc (String.make 12000 'x')) ()
  in
  run t;
  let view = editor t in
  let offset = Host.scroll_by t (point 25000. 0.) in
  check (offset.x = 25000.) "virtualized inline gap reserves scroll width";
  run t;
  check (View.Editor_view.coords_for_char view 9000 = None)
    "virtual gap has no grapheme geometry";
  let hit = Option.get (View.Editor_view.pos_at_coords view { x = 20.; y = 5. }) in
  let r = Option.get (View.Editor_view.coords_at_pos view hit) in
  check (hit > 4000 && r.left = 20.) "hit resolves visible text past a scaled inline gap";
  destroy t

let scaled_scroll_anchor () =
  let t = Host.create ~bounds:(bounds 0. 0. 100. 80.) ~scale:(point 1. 2.)
      ~shaper:(Native.Layout_shaper.monospace ~advance:5. ~line_height:10.)
      ~doc:(State.Text.of_lines (List.init 100 (fun _ -> utf16 "abcdef"))) () in
  run t;
  let view = editor t in
  ignore (Host.scroll_by t (point 0. 200.));
  run t;
  let visible = 20 * 7 in
  let anchor_top pos = (Option.get (View.Editor_view.coords_at_pos view pos)).top in
  let previous = anchor_top visible in
  specs t [ State.Transaction.spec
              ~changes:(Edit { from = 15 * 7; to_ = None;
                               insert = Some (String (utf16 "insert\n")) }) () ];
  run t;
  check (anchor_top (visible + 7) = previous)
    "scaled scroll anchoring keeps the same line at the same client Y";
  destroy t

let auxiliary_surfaces () =
  let t =
    Host.create ~bounds:(bounds 0. 0. 80. 40.)
      ~insets:{ panel_top = 6.; panel_bottom = 4.; gutter_before = 10.; gutter_after = 8. }
      ~doc:(doc "abc") ()
  in
  let s = surface t in
  let put slot r =
    let node = s.create Native.Surface.Element in
    s.insert ~parent:(s.root slot) ~before:None node;
    s.place node (Some r);
    node
  in
  let panel = put (Native.Surface.Panel `Top) (bounds 0. 0. 80. 8.) in
  let gutter = put (Gutter `Before) (bounds 0. 0. 12. 20.) in
  let layer = put (Layer `Above) (bounds 1. 1. 5. 5.) in
  let tooltip = put Tooltip (bounds 12. 7. 20. 12.) in
  let snapshot = Host.snapshot t in
  let at x y = Host.pixel_at snapshot (point x y) in
  check (at 3. 5. = Some (Surface (Host.node_id t panel))) "panel paint";
  check (at 3. 6. = Some (Surface (Host.node_id t gutter))) "panel clipping";
  check (at 11. 7. = Some (Surface (Host.node_id t layer))) "above layer paints over glyphs";
  check (at 13. 8. = Some (Surface (Host.node_id t tooltip))) "tooltip overlaps the layer";
  let id = Host.node_id t tooltip in
  s.insert ~parent:(s.root (Panel `Bottom)) ~before:None tooltip;
  s.place tooltip (Some (bounds 0. 0. 10. 4.));
  check (Host.pixel_at (Host.snapshot t) (point 1. 39.) = Some (Surface id)) "move preserves node";
  List.iter (fun node -> s.detach node; s.release node) [ panel; gutter; layer; tooltip ];
  destroy t

let input_and_ime () =
  let observed = ref [] in
  let observe name _ event =
    match View.View_event.get (Native.Editor_host.event_key name) event with
    | Some payload -> observed := payload :: !observed
    | None -> failwith "wrong typed native event payload"
  in
  let clipboard = Native.Fake_host.make_clipboard [] in
  let t =
    Host.create ~bounds:(bounds 0. 0. 70. 40.) ~doc:(doc "ab") ~clipboard
      ~extensions:(View.Editor_view.event_observers
        [ "keydown", observe "keydown"; "pointerdown", observe "pointerdown";
          "paste", observe "paste" ]) ()
  in
  let view = editor t in
  View.Editor_view.focus view;
  Host.advance_to t 0.;
  check (View.Editor_view.has_focus view) "native focus";
  let mods : Input.modifiers = { alt = false; ctrl = false; meta = false; shift = false } in
  let key = Input.Key_down
      { key = Named "ArrowLeft"; base_key = None; shifted_key = None;
        physical_key = None; legacy_code = None; modifiers = mods;
        is_modifier = false; repeat = false; composing = None }
  in
  let pointer = Input.Pointer (Down,
      { pointer_id = 1; device = Mouse; at = point 1. 1.; button = Some Primary;
        buttons = [ Primary ]; click_count = 1; modifiers = mods })
  in
  let paste = Input.Clipboard (Paste_request, None) in
  let clipboard = (Host.host t).input.clipboard in
  let lone = State.Utf16.of_code_units [| 0xd800 |] in
  check (clipboard.replace [ (Plain_text, lone) ] = Ok ()) "atomic clipboard write";
  check (clipboard.read_format Plain_text = Some lone) "UTF-16 clipboard payload";
  List.iter (fun event -> ignore (Host.emit t ~target:(root t) event)) [ key; pointer; paste ];
  check (!observed = [ paste; pointer; key ]) "events reach shared View observers";
  let before = Option.get (Host.surrounding_text t) in
  let emit phase revision marked =
    ignore (Host.emit t (Input.Composition { phase; revision; marked }))
  in
  emit Start before.revision (Some { from = 0; to_ = 1 });
  check (View.Editor_view.composing view) "accepted composition";
  check ((Option.get (Host.surrounding_text t)).marked = Some { from = 0; to_ = 1 })
    "marked range is returned to the host";
  let selection : G.selection = { anchor = 1; head = 1; affinity = After } in
  let edit =
    Input.Text_edit { revision = before.revision; replace = { from = 0; to_ = 1 };
                      insert = lone; selection = Some selection }
  in
  ignore (Host.emit t edit);
  let after = Option.get (Host.surrounding_text t) in
  check (after.revision <> before.revision && State.Utf16.get after.text 0 = 0xd800)
    "native IME commit preserves the code unit";
  ignore (Host.emit t edit);
  emit End before.revision None;
  ignore (Host.emit t (Input.Selection_changed
    { revision = before.revision;
      selection = Some { anchor = 0; head = 2; affinity = Before } }));
  check (View.Editor_view.composing view && Host.surrounding_text t = Some after)
    "stale edit and composition are discarded";
  check ((Host.host t).input.selection () = Some selection)
    "a stale native selection leaves the authoritative caret in place";
  ignore (Host.emit t (Input.Selection_changed
    { revision = before.revision; selection = None }));
  check ((Host.host t).input.selection () = Some selection)
    "a stale selection clear also leaves the authoritative caret in place";
  emit End after.revision None;
  check (not (View.Editor_view.composing view)) "current composition ends";
  destroy t;
  check (Host.surrounding_text t = None) "teardown clears surrounding text"

let overlay_focus () =
  let module Overlay = View.Overlay in
  let overlay =
    Overlay.make ~key:"focus-test" (Panel `Top)
      (Overlay.element ~focus:true "button" [ Overlay.text "Accept" ])
  in
  let t =
    Host.create ~bounds:(bounds 0. 0. 70. 40.) ~doc:(doc "abc")
      ~extensions:(State.Facet.of_ View.Editor_view.overlays (fun _ -> [overlay])) ()
  in
  let view = editor t in
  run t;
  check (View.Editor_view.has_overlay_focus view) "overlay owns native focus";
  let s = surface t in
  let external_node = s.create Native.Surface.Element in
  ignore
    (Host.emit t ~target:external_node
       (Input.Focus_changed { content_focused = false; window_focused = true }));
  check (not (View.Editor_view.has_overlay_focus view))
    "same-window focus outside the editor clears overlay focus";
  s.release external_node;
  destroy t

let fold_placeholder () =
  let module Language = Codemirror_ml_language in
  let module Editor = View.Editor_view in
  let service _state from _to =
    if from = 0 then Some { Language.Fold.from = 1; to_ = 4 } else None
  in
  let t =
    Host.create ~bounds:(bounds 0. 0. 80. 40.) ~doc:(doc "{\nx\n}")
      ~extensions:
        (State.Extension.group
           [
             State.Facet.of_ Language.Fold.fold_service service;
             State.Facet.of_ Editor.keymap Language.Editor_fold.fold_keymap;
           ])
      ()
  in
  let view = editor t in
  run t;
  let result =
    Editor.handle_keydown view
      {
        View.Keymap.key = View.Keymap.key_of_name "[";
        base_key = None;
        shifted_key = None;
        is_modifier = false;
        modifiers = { View.Keymap.no_modifiers with ctrl = true; alt = true };
      }
  in
  check result.handled "fold all keyboard shortcut";
  run t;
  let first = List.hd (Host.children t (root t)) in
  let node =
    List.find (fun node -> Host.children t node <> []) (Host.children t first)
  in
  let label = List.hd (Host.children t node) in
  let rect = Option.get ((surface t).rect node) in
  check (rect.right > rect.left) "fold replacement occupies visible width";
  let at = point ((rect.left +. rect.right) /. 2.) ((rect.top +. rect.bottom) /. 2.) in
  let disposition =
    Host.emit t ~target:label
      (Input.Pointer
         ( Up,
           {
             pointer_id = 1;
             device = Mouse;
             at;
             button = Some Primary;
             buttons = [];
             click_count = 1;
             modifiers = { ctrl = false; meta = false; shift = false; alt = false };
           } ))
  in
  check disposition.prevent_default "the fold placeholder handles the click";
  check
    (State.Range_set.is_empty (Language.Fold.folded_ranges (Editor.state view)))
    "pointer activation unfolds the retained replacement";
  destroy t

let main () =
  layout_and_retention ();
  scrolling ();
  horizontal_line_gap ();
  scaled_scroll_anchor ();
  auxiliary_surfaces ();
  input_and_ime ();
  overlay_focus ();
  fold_placeholder ()

let () = main ()
