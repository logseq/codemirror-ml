(* Behavioral assertions from CodeMirror View 6.44.2's test/webtest-draw.ts.
   The test host provides uniform line rectangles and a clamped scroller. *)
open Codemirror_ml_state
module Target = Codemirror_ml_view__Scroll_target
module Layout = Codemirror_ml_view__Scroll_layout

let viewport : Layout.rect =
  { left = 0.; right = 100.; top = 0.; bottom = 150. }

let state () =
  Editor_state.create ~doc:(String (Utf16.of_utf8 (String.make 500 '\n'))) ()

let coords_at scroll pos _side : Layout.rect option =
  let top = (float_of_int pos *. 10.) -. !scroll in
  Some { left = 0.; right = 0.; top; bottom = top +. 10. }

let reveal scroll target =
  let scroller =
    Layout.element ~bounds:viewport ~offset_width:100. ~offset_height:150.
      ~client_width:100. ~client_height:150. ~scroll_x:false ~scroll_y:true
      ~stop:false
      ~contains:(fun _ -> false)
      ~scroll_by:(fun delta ->
        let before = !scroll in
        scroll := max 0. (min 4860. (before +. delta.dy));
        { dx = 0.; dy = !scroll -. before })
  in
  Layout.reveal target ~coords_at:(coords_at scroll)
    ~line_top:(fun pos -> float_of_int pos *. 10.)
    ~set_scroll:(fun ~left:_ ~top -> scroll := top)
    ~direction:Ltr ~offset_width:100. ~offset_height:150. ~covered:[]
    [ scroller ]

let assert_top_visible scroll pos =
  let rect = Option.get (coords_at scroll pos Layout.After) in
  assert (viewport.top <= rect.top)

let assert_bottom_visible scroll pos =
  let rect = Option.get (coords_at scroll pos Layout.After) in
  assert (viewport.bottom >= rect.bottom)

let scrolls_the_selection_into_view_when_asked () =
  let scroll = ref 0. in
  let spec =
    Transaction.spec
      ~selection:(Editor_selection.single 250)
      ~scroll_into_view:true ()
  in
  let transaction = Editor_state.update (state ()) [ spec ] in
  assert (Transaction.scroll_into_view transaction);
  reveal scroll
    (Target.of_selection
       (Editor_selection.main (Transaction.new_selection transaction)));
  assert_top_visible scroll 250;
  assert_bottom_visible scroll 250

let can_scroll_ranges_into_view () =
  let scroll = ref 0. in
  let state = ref (state ()) in
  let dispatch range =
    let spec = Transaction.spec ~effects:[ Target.scroll_into_view range ] () in
    let transaction = Editor_state.update !state [ spec ] in
    state := Transaction.state transaction;
    List.iter
      (fun request ->
        reveal scroll
          (Target.clip
             (Option.get (State_effect.get Target.effect_key request))
             !state))
      (Transaction.effects transaction)
  in
  dispatch (Selection_range.cursor 250);
  assert_top_visible scroll 250;
  assert_bottom_visible scroll 250;
  dispatch (Selection_range.range ~anchor:403 400);
  assert_top_visible scroll 400;
  assert_bottom_visible scroll 403;
  dispatch (Selection_range.range ~anchor:300 400);
  assert_top_visible scroll 400;
  assert_bottom_visible scroll 400;
  dispatch (Selection_range.range ~anchor:150 100);
  assert_top_visible scroll 100;
  assert_bottom_visible scroll 100

let run () =
  let cases =
    [
      ( "scrolls the selection into view when asked",
        scrolls_the_selection_into_view_when_asked );
      ("can scroll ranges into view", can_scroll_ranges_into_view);
    ]
  in
  List.iter
    (fun (name, test) ->
      test ();
      Printf.printf "EditorView drawing / %s\n" name)
    cases
