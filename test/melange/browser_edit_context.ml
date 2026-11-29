module Browser = Codemirror_ml_melange
module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Bridge = Browser.Editor_edit_context
module Mobile = Browser.Editor_mobile
module Context = Browser.Edit_context
module Dom = Browser.Dom
module Geometry = Browser.Geometry
module Range = State.Selection_range
module Selection = State.Editor_selection

let require label = function Some value -> value | None -> failwith label
let check label condition = if not condition then failwith label
let text = State.Utf16.of_utf8
let browser_text = Browser.Utf16.of_js_string
let units array = Result.get_ok (Browser.Utf16.of_code_units array)
let text_insert value = State.Change_set.String (text value)

external attached : Dom.element -> Context.t option = "editContext"
[@@mel.get] [@@mel.return null_to_opt]

external character_bounds : Context.t -> Geometry.rect array = "characterBounds"
[@@mel.send]

let send_text_update :
    Context.t -> int -> int -> Browser.Utf16.t -> int -> int -> unit =
  [%mel.raw
    {|(context, from, to, text, anchor, head) => {
    context.updateText(from, to, text)
    context.updateSelection(anchor, head)
    context.dispatchEvent(new TextUpdateEvent("textupdate", {
      updateRangeStart: from, updateRangeEnd: to, text,
      selectionStart: anchor, selectionEnd: head
    }))
  }|}]

let send_composition : Context.t -> string -> unit =
  [%mel.raw
    {|(context, type) => { context.dispatchEvent(new CompositionEvent(type)) }|}]

let send_bounds : Context.t -> int -> int -> unit =
  [%mel.raw
    {|(context, rangeStart, rangeEnd) => {
    context.dispatchEvent(new CharacterBoundsUpdateEvent("characterboundsupdate", {
      rangeStart, rangeEnd
    }))
  }|}]

let send_format : Context.t -> int -> int -> unit =
  [%mel.raw
    {|(context, rangeStart, rangeEnd) => {
    context.dispatchEvent(new TextFormatUpdateEvent("textformatupdate", {
      textFormats: [new TextFormat({
        rangeStart, rangeEnd, underlineStyle: "dashed", underlineThickness: "thin"
      })]
    }))
  }|}]

let spell_check : Dom.element -> Dom.node -> Browser.Utf16.t -> bool =
  [%mel.raw
    {|(content, node, value) => {
    const dataTransfer = new DataTransfer()
    dataTransfer.setData("text/plain", value)
    return !content.dispatchEvent(new InputEvent("beforeinput", {
      inputType: "insertReplacementText", dataTransfer, cancelable: true,
      targetRanges: [new StaticRange({
        startContainer: node, startOffset: 4, endContainer: node, endOffset: 7
      })]
    }))
  }|}]

let check_selection editor ~anchor ~head =
  let actual =
    Selection.main (State.Editor_state.selection (Editor.state editor))
  in
  check "directed State selection"
    (Range.anchor actual = anchor && Range.head actual = head)

let check_slice editor ~from ~to_ value =
  check "State document slice"
    (State.Utf16.equal
       (State.Editor_state.slice_doc (Editor.state editor) ~from ~to_ ())
       value)

let add document parent tag =
  let child = Dom.create_element document tag in
  Dom.append_child (Dom.node_of_element parent) (Dom.node_of_element child);
  child

let control document =
  let body = require "document body" (Dom.body document) in
  let editor = add document body "div" in
  let scroller = add document editor "div" in
  (editor, scroller, add document scroller "div")

let patch ?to_ editor from value =
  let changes =
    State.Change_set.Edit { from; to_; insert = Some (text_insert value) }
  in
  Result.get_ok
    (Editor.dispatch_specs editor [ State.Transaction.spec ~changes () ])

let select editor ~anchor ~head =
  let selection = Selection.single ~head anchor in
  Result.get_ok
    (Editor.dispatch_specs editor [ State.Transaction.spec ~selection () ])

let test_editor_context document =
  let container, scroller, content = control document in
  let binding =
    Browser.Editor_host.bind_retained ~root:(Dom.Document document)
      ~editor:container ~scroller ~content ()
  in
  let bridge = ref None in
  let on_update update =
    let editable =
      State.Editor_state.facet (View.View_update.state update) Editor.editable
    in
    Option.iter (fun bridge -> Bridge.sync bridge ~editable update) !bridge
  in
  let extensions = State.Facet.of_ Editor.update_listener on_update in
  let make_state ?(editable = true) ?(read_only = false) ?selection value =
    let extensions =
      State.Extension.group
        [
          extensions;
          State.Facet.of_ Editor.editable editable;
          State.Facet.of_ State.Editor_state.read_only_facet read_only;
        ]
    in
    State.Editor_state.create ~doc:(text_insert value) ~extensions ?selection ()
  in
  let editor =
    Editor.create ~host:binding.host
      ~state:
        (make_state ~selection:(Selection.single 25_000)
           (String.make 50_000 'a'))
      ()
  in
  binding.attach editor;
  let state () = Editor.state editor in
  let input = ref View.Input.initial
  and reject_input = ref false
  and notifications = ref [] in
  let transition event =
    let next, _ = View.Input.reduce !input event in
    input := next;
    Editor.set_composing editor (View.Input.started next)
  in
  let apply_edit edit new_main =
    if not !reject_input then (
      let next, transaction =
        View.Domchange.apply_edit !input ~state:(state ()) ~now_ms:0. ~new_main
          ~composition_span_after:None ~atomic_boundary:None edit
      in
      input := next;
      Option.iter
        (fun transaction -> Result.get_ok (Editor.dispatch editor transaction))
        transaction)
  in
  let apply_selection selection =
    Result.get_ok
      (Editor.dispatch_specs editor
         [ State.Transaction.spec ~selection ~user_event:"select" () ])
  in
  let last_format = ref View.Decoration.none in
  let char_rect pos =
    Option.map
      (fun (r : View.View_host.rect) ->
        Geometry.rect ~x:r.left ~y:r.top ~width:(r.right -. r.left)
          ~height:(r.bottom -. r.top))
      (Editor.coords_for_char editor pos)
  in
  let select_bounds () = Some (Geometry.element_box content) in
  let create ?enable () =
    Bridge.create ?enable ~content ~get_state:state ~editable:true ~apply_edit
      ~apply_selection
      ~composition_start:(fun () ->
        notifications := `Start :: !notifications;
        transition
          (Begin_or_update
             {
               read_only = false;
               selection = State.Editor_state.selection (state ());
               main_spans_line_blocks = false;
             }))
      ~composition_end:(fun () ->
        notifications := `End :: !notifications;
        transition End_direct)
      ~set_formatting:(fun decorations -> last_format := decorations)
      ~char_rect ~selection_rect:select_bounds ()
  in
  check "desktop default leaves contenteditable transport in place"
    (create () = None);
  let instance =
    require "modern Chromium EditContext" (create ~enable:Always ())
  in
  bridge := Some instance;
  let context = require "EditContext attached" (attached content) in
  check "bounded initial window"
    (Browser.Utf16.length (Context.text context) = 20_000);
  patch editor 10 "P";
  check "edit before context shifts its mapping"
    (Context.selection context = (10_000, 10_000));
  patch editor 24_999 "Q";
  check "edit within context updates it immediately"
    (Browser.Utf16.get (Context.text context) 9_998 = Char.code 'Q');
  let ime = units [| 0xd83d; 0xde00; 0xd800 |] in
  send_composition context "compositionstart";
  check "composition starts in EditorView" (Editor.composing editor);
  send_text_update context 10_001 10_001 ime 10_004 10_004;
  check_slice editor ~from:25_002 ~to_:25_005
    (State.Utf16.of_code_units [| 0xd83d; 0xde00; 0xd800 |]);
  check "acknowledged native edit appears once"
    (Browser.Utf16.length (Context.text context) = 20_004);
  let composing_text = Context.text context in
  patch editor 15_004 "D";
  check "unrelated local edit leaves the OS composition buffer untouched"
    (Context.text context = composing_text);
  reject_input := true;
  send_text_update context 2 3 (browser_text "z") 10_004 10_004;
  check "filter rejection restores the original buffer during composition drift"
    (Context.text context = composing_text);
  reject_input := false;
  send_text_update context 10_004 10_004 (browser_text "c") 10_005 10_005;
  check_slice editor ~from:25_006 ~to_:25_007 (text "c");
  send_composition context "compositionend";
  check "composition ends in EditorView"
    ((not (Editor.composing editor)) && !notifications = [ `End; `Start ]);
  check "composition end recenters a drifted window"
    (Context.selection context = (10_000, 10_000));
  reject_input := true;
  let original = Context.text context in
  send_text_update context 9_997 10_000 (browser_text "discarded") 10_006 10_006;
  check "rejected input rolls back native text and selection"
    (Context.text context = original
    && Context.selection context = (10_000, 10_000));
  reject_input := false;
  send_text_update context 10_000 10_000 (browser_text "") 10_004 9_996;
  check_selection editor ~anchor:25_011 ~head:25_003;
  select editor ~anchor:50_000 ~head:0;
  let viewport_selection = Context.selection context in
  check "far anchor is clipped in the context" (viewport_selection = (10_000, 0));
  send_text_update context 0 10_000 (browser_text "x") 1 1;
  check_selection editor ~anchor:1 ~head:1;
  check "a replacement at the context boundary extends to the far anchor"
    (State.Text.length (State.Editor_state.doc (state ())) = 8);
  select editor ~anchor:0 ~head:1;
  Result.get_ok (Editor.set_state editor (make_state "abc def"));
  Bridge.reset instance ~editable:true;
  check "State replacement invalidates the old context"
    (Context.text context = browser_text "abc def");
  let node =
    (require "retained text node" (binding.dom_at_pos ~pos:4 ~side:1)).node
  in
  let target = Dom.target_of_node (Dom.node_of_element content) in
  let listener =
    Browser.Input.listen target Browser.Input.beforeinput (fun event ->
        if
          Bridge.handle_beforeinput instance ~pos_from_dom:binding.pos_from_dom
            event
        then Browser.Input.prevent_default event)
  in
  check "EditContext spell-check input is consumed"
    (spell_check content node (browser_text "xyz"));
  check_slice editor ~from:0 ~to_:7 (text "abc xyz");
  Browser.Input.remove listener;
  Editor.measure editor;
  Bridge.measure instance;
  send_bounds context 1 3;
  let bounds = character_bounds context in
  check "browser receives character geometry from retained EditorView"
    (Array.length bounds = 2
    && Geometry.right bounds.(0) > Geometry.left bounds.(0));
  send_format context 1 3;
  check "browser formats become editor decorations"
    (State.Range_set.size (View.Decoration.indexed_ranges !last_format) = 1);
  Result.get_ok (Editor.set_state editor (make_state ~read_only:true "lock"));
  Bridge.reset instance ~editable:true;
  send_text_update context 0 4 (browser_text "fail") 4 4;
  check "read-only EditorView restores unchanged context text"
    (Context.text context = browser_text "lock");
  Result.get_ok
    (Editor.set_state editor (make_state ~editable:false "no input"));
  Bridge.reset instance ~editable:false;
  check "noneditable EditorView detaches the context" (attached content = None);
  Bridge.detach instance;
  check "detached browser events no longer drive State"
    ((send_composition context "compositionstart";
      !notifications)
    = [ `End; `Start ]);
  Result.get_ok (Editor.destroy editor);
  let body = require "document body" (Dom.body document) in
  Dom.remove_child (Dom.node_of_element body) (Dom.node_of_element container)

type mobile_environment

let emulate_mobile : unit -> mobile_environment =
  [%mel.raw
    {|() => {
    const savedSet = window.setTimeout, savedClear = window.clearTimeout
    const userAgent = Object.getOwnPropertyDescriptor(navigator, "userAgent")
    Object.defineProperty(navigator, "userAgent", {
      configurable: true, value: "Mozilla/5.0 (Linux; Android 15) Chrome/154.0 Mobile"
    })
    let next = 0, current = 0
    const timeouts = new Map()
    window.setTimeout = (callback, delay) => {
      const timer = ++next
      timeouts.set(timer, { callback, at: current + delay })
      return timer
    }
    window.clearTimeout = timer => timeouts.delete(timer)
    return {
      tick(ms) {
        current += ms
        for (const [id, timer] of timeouts) if (timer.at <= current) {
          timeouts.delete(id)
          timer.callback()
        }
      },
      restore() {
        window.setTimeout = savedSet
        window.clearTimeout = savedClear
        if (userAgent) Object.defineProperty(navigator, "userAgent", userAgent)
        else delete navigator.userAgent
      }
    }
  }|}]

external tick : mobile_environment -> int -> unit = "tick" [@@mel.send]
external restore : mobile_environment -> unit = "restore" [@@mel.send]

let test_android_selection document =
  let body = require "document body" (Dom.body document) in
  let content = add document body "div" in
  let flushes = ref 0 in
  let create () =
    Mobile.create ~content ~flush_selection:(fun () -> incr flushes) ()
  in
  check "desktop leaves selection writes immediate" (create () = None);
  let environment = emulate_mobile () in
  let mobile = require "Android selection helper" (create ()) in
  Mobile.touch_cancel mobile;
  check "selection writes are deferred during a native handle drag"
    (Mobile.defer_selection_write mobile);
  tick environment 900;
  Mobile.selection_changed mobile;
  tick environment 999;
  check "selection changes keep drag deferral alive" (!flushes = 0);
  tick environment 1;
  check "quiet period flushes deferred writes once"
    (!flushes = 1 && not (Mobile.defer_selection_write mobile));
  Mobile.touch_cancel mobile;
  ignore (Mobile.defer_selection_write mobile);
  Mobile.end_selection mobile;
  tick environment 1000;
  check "context menu forces an immediate, single flush" (!flushes = 2);
  Mobile.touch_cancel mobile;
  ignore (Mobile.defer_selection_write mobile);
  Mobile.destroy mobile;
  tick environment 1000;
  check "destroy cancels the handle timer" (!flushes = 2);
  restore environment;
  Dom.remove_child (Dom.node_of_element body) (Dom.node_of_element content)

let run () =
  let document = require "browser document" (Dom.global_document ()) in
  if
    Mobile.supports_edit_context
      (require "document body" (Dom.body document))
      ~android_only:false
  then test_editor_context document
  else
    Js.log
      "EditContext adapter skipped because this Chromium version lacks support";
  test_android_selection document
