module Host = Codemirror_ml_melange
module Dom = Host.Dom
module Text = Host.Utf16
module Selection = Host.Selection
module Geometry = Host.Geometry
module Input = Host.Input
module Observer = Host.Dom_observer
module Context = Host.Edit_context

let require label = function Some value -> value | None -> failwith label
let check label condition = if not condition then failwith label

let units text = Text.to_code_units text
let source_units = [| 65; 0xd83d; 0xde00; 0xd800; 66; 0xdc00 |]
let source = Result.get_ok (Text.of_code_units source_units)

let shadow : Dom.element -> Dom.shadow_root =
  [%mel.raw {|element => element.attachShadow({mode: "open"})|}]

let bogus_selection : Selection.t -> unit -> unit =
  [%mel.raw {|selection => {
    Object.defineProperty(selection, "anchorOffset", { value: 1000, configurable: true })
    return () => { delete selection.anchorOffset }
  }|}]

external element_of_frame : Dom.element -> Dom.document = "contentDocument" [@@mel.get]
external attached : Context.t -> Dom.element array = "attachedElements" [@@mel.send]

let send_key : Dom.node -> bool =
  [%mel.raw {|node => node.dispatchEvent(new KeyboardEvent("keydown", {
    key: "A", code: "KeyA", bubbles: true, cancelable: true, shiftKey: true
  }))|}]

let send_input : Dom.node -> Dom.node -> Text.t -> bool =
  [%mel.raw {|(node, textNode, text) => node.dispatchEvent(new InputEvent("beforeinput", {
    inputType: "insertCompositionText", isComposing: true, bubbles: true,
    cancelable: true, data: text, targetRanges: [new StaticRange({
      startContainer: textNode, startOffset: 1, endContainer: textNode, endOffset: 3
    })]
  }))|}]

let send_composition : Dom.node -> Text.t -> unit =
  [%mel.raw {|(node, text) => {
    node.dispatchEvent(new CompositionEvent("compositionupdate", { data: text, bubbles: true }))
  }|}]

let send_mouse : Dom.node -> unit =
  [%mel.raw {|node => {
    node.dispatchEvent(new MouseEvent("mousedown", {
      bubbles: true, clientX: 12, clientY: 34, button: 0, buttons: 1, detail: 2, altKey: true
    }))
  }|}]

let send_paste : Dom.node -> Text.t -> bool =
  [%mel.raw {|(node, text) => {
    const data = new DataTransfer()
    data.setData("text/plain", text)
    return node.dispatchEvent(new ClipboardEvent("paste", {
      clipboardData: data, bubbles: true, cancelable: true
    }))
  }|}]

let send_drop : Dom.node -> Text.t -> unit =
  [%mel.raw {|(node, text) => {
    const data = new DataTransfer()
    data.setData("Text", text)
    data.items.add(new File(["file payload"], "sample.txt", {type: "text/plain"}))
    node.dispatchEvent(new DragEvent("drop", {dataTransfer: data, bubbles: true}))
  }|}]

let send_context_text : Context.t -> Text.t -> unit =
  [%mel.raw {|(context, text) => {
    context.dispatchEvent(new TextUpdateEvent("textupdate", {
      updateRangeStart: 1, updateRangeEnd: 3, selectionStart: 4, selectionEnd: 2, text
    }))
  }|}]

let add document parent tag =
  let child = Dom.create_element document tag in
  Dom.append_child parent (Dom.node_of_element child);
  child

let test_roots document body =
  (* Use both a slotted node and a different document/realm. *)
  let host = add document body "div" in
  let root = shadow host in
  let root_node = Dom.node_of_shadow_root root in
  ignore (add document root_node "slot");
  let slotted = add document (Dom.node_of_element host) "span" in
  let slot_child = Dom.node_of_element slotted in
  (match Dom.root slot_child with
   | Some (Dom.Shadow_root found) ->
       check "slotted root identity" (Dom.same_node (Dom.node_of_shadow_root found) root_node)
   | _ -> failwith "slotted node did not resolve to its shadow root");
  let frame = add document body "iframe" in
  let frame_doc = element_of_frame frame in
  let frame_body = require "frame body" (Dom.body frame_doc) in
  let frame_element = add frame_doc (Dom.node_of_element frame_body) "div" in
  let observer = require "frame observer" (Observer.create frame_element (fun _ -> ())) in
  Observer.start observer;
  Dom.set_attribute frame_element "data-test" "iframe";
  check "frame mutation" (Observer.length (Observer.take_records observer) = 1);
  Observer.stop observer;
  let shadow_element = add document root_node "div" in
  let queried = require "shadow root query"
    (Dom.query_selector (Dom.Shadow_root root) "div")
  in
  check "shadow query element identity"
    (Dom.same_node (Dom.node_of_element queried) (Dom.node_of_element shadow_element));
  let shadow_text = Dom.create_text document source in
  let shadow_node = Dom.node_of_text shadow_text in
  Dom.append_child (Dom.node_of_element shadow_element) shadow_node;
  let selection = require "shadow selection" (Selection.get (Dom.Shadow_root root)) in
  Selection.collapse selection { node = shadow_node; offset = 2 };
  let selected = require "shadow snapshot" (Selection.read selection) in
  check "shadow selection node" (Dom.same_node selected.anchor.node shadow_node);
  Selection.clear selection

let test_dom document parent text =
  let node = Dom.node_of_text text in
  let extra = Dom.create_text document (Text.of_js_string "!") |> Dom.node_of_text in
  Dom.insert_before parent extra ~before:(Some node);
  check "incremental insertion order"
    (Dom.same_node (require "first child" (Dom.child_at parent 0)) extra);
  Dom.remove_child parent extra;
  check "original node identity"
    (Dom.same_node (require "original child" (Dom.first_child parent)) node);
  check "text preserves JavaScript code units" (units (Dom.text text) = source_units);
  check "text max offset counts code units" (Dom.max_offset node = Array.length source_units)

let test_selection_and_geometry document editor text =
  let node = Dom.node_of_text text in
  let selection = require "window selection" (Selection.get (Dom.Document document)) in
  Selection.set selection ~direction:Backward ~anchor:{ node; offset = 3 } ~focus:{ node; offset = 1 };
  let selected = require "backwards selection" (Selection.read selection) in
  check "directed UTF-16 selection"
    (Dom.same_node selected.anchor.node node && selected.anchor.offset = 3
     && Dom.same_node selected.focus.node node && selected.focus.offset = 1);
  check "text anchor belongs to editor" (Selection.is_inside editor selected);
  let undo = bogus_selection selection in
  let clipped = Fun.protect ~finally:undo (fun () ->
    require "clipped selection" (Selection.read selection))
  in
  check "browser offset clipped to text length"
    (clipped.anchor.offset = Array.length source_units && clipped.focus.offset = 1);
  Selection.clear selection;
  check "clear selection" (Selection.read selection = None);
  let range = Geometry.scratch document in
  let rects = Geometry.text_rects range text ~from:1 ~to_:3 in
  let rect = require "text rectangle" (Geometry.get rects 0) in
  check "nonempty astral glyph geometry"
    (Geometry.length rects > 0 && Geometry.right rect > Geometry.left rect);
  check "out-of-range rectangle" (Geometry.get rects (Geometry.length rects) = None);
  let box = Geometry.text_box range text ~from:0 ~to_:6 in
  check "reused range covers text" (Geometry.right box >= Geometry.right rect);
  let element = Geometry.element_box editor in
  check "text inside editor block"
    (Geometry.left element <= Geometry.left box && Geometry.top element <= Geometry.top box)

let test_input parent editor text =
  let node = Dom.node_of_element editor in
  let target = Dom.target_of_node node in
  let keyboard_calls = ref 0 in
  let handler event =
    incr keyboard_calls;
    check "keyboard key and modifier"
      (Text.to_js_string (Input.key event) = "A" && Input.code event = "KeyA"
       && (Input.modifiers event).shift);
    let event_node = require "event target node" (Option.bind (Input.target event) Dom.node_of_target) in
    check "event target identity" (Dom.same_node node event_node);
    Input.prevent_default event;
    check "synchronously prevented" (Input.default_prevented event)
  in
  let parent_target = Dom.target_of_node parent in
  let first = Input.listen ~capture:true parent_target Input.keydown handler in
  let second = Input.listen ~capture:true parent_target Input.keydown handler in
  let fallback = Input.listen ~passive:true target Input.keydown Input.prevent_default in
  check "cancelable keyboard event" (not (send_key node) && !keyboard_calls = 2);
  Input.remove first;
  Input.remove first;
  check "remove first independent callback" (not (send_key node) && !keyboard_calls = 3);
  Input.remove second;
  check "removed capture and passive prevention" (send_key node && !keyboard_calls = 3);
  Input.remove fallback;
  let before = Input.listen target Input.beforeinput (fun event ->
    let data = require "beforeinput data" (Input.input_data event) in
    check "beforeinput payload"
      (Input.input_type event = "insertCompositionText" && Input.is_composing event
       && units data = source_units);
    let ranges = Input.target_ranges event in
    check "native beforeinput target range"
      (Array.length ranges = 1
       && Dom.same_node ranges.(0).start.node (Dom.node_of_text text)
       && ranges.(0).start.offset = 1 && ranges.(0).end_.offset = 3);
    Input.prevent_default event)
  in
  check "beforeinput canceled" (not (send_input node (Dom.node_of_text text) source));
  Input.remove before;
  let events = ref [] in
  let composition = Input.listen target Input.compositionupdate (fun event ->
    check "composition payload" (units (Input.composition_data event) = source_units);
    events := "composition" :: !events)
  in
  let mouse = Input.listen target Input.mousedown (fun event ->
    let event_mouse = Input.mouse event in
    check "mouse payload" (event_mouse.x = 12. && event_mouse.y = 34.
      && event_mouse.button = 0 && event_mouse.buttons = 1 && event_mouse.detail = 2
      && (Input.modifiers event).alt);
    events := "mouse" :: !events)
  in
  let paste = Input.listen target Input.paste (fun event ->
    let transfer = require "clipboardData" (Input.clipboard_data event) in
    check "clipboard text code units" (units (Input.get_data transfer ~mime:"text/plain") = source_units);
    Input.set_data transfer ~mime:"Text" (Text.of_js_string "replacement");
    check "clipboard text replacement"
      (Text.to_js_string (Input.get_data transfer ~mime:"text/plain") = "replacement");
    events := "paste" :: !events;
    Input.prevent_default event)
  in
  send_composition node source;
  send_mouse node;
  check "paste canceled" (not (send_paste node source));
  check "event delivery order" (!events = ["paste"; "mouse"; "composition"]);
  List.iter Input.remove [composition; mouse; paste];
  let dropped = ref None in
  let drop = Input.listen target Input.drop (fun event ->
    let transfer = require "drop dataTransfer" (Input.drag_data event) in
    check "drop text preserves code units" (units (Input.get_data transfer ~mime:"Text") = source_units);
    let files = Input.files transfer in
    check "drop file count" (Input.file_count files = 1);
    dropped := Input.file_at files 0)
  in
  send_drop node source;
  Input.remove drop;
  require "dropped file" !dropped

let test_edit_context editor =
  match Context.create editor ~text:source ~anchor:5 ~head:2 with
  | None -> check "unsupported EditContext" (not (Context.supported editor))
  | Some context ->
      check "EditContext initialization"
        (Context.supported editor && units (Context.text context) = source_units
         && Context.selection context = (5, 2));
      Context.attach editor context;
      check "EditContext attached" (Array.length (attached context) = 1);
      let updates = ref 0 in
      let subscription = Context.listen context {
        text_update = (fun update ->
          check "EditContext textupdate payload"
            (update.from = 1 && update.to_ = 3 && update.anchor = 4 && update.head = 2
             && units update.text = source_units);
          incr updates);
        format_update = ignore;
        character_bounds_update = (fun ~from:_ ~to_:_ -> ());
        composition_start = (fun () -> ());
        composition_end = (fun () -> ());
      } in
      send_context_text context source;
      check "EditContext event delivered" (!updates = 1);
      Context.remove subscription;
      Context.remove subscription;
      send_context_text context source;
      check "EditContext event removed" (!updates = 1);
      Context.update_selection context ~anchor:1 ~head:3;
      check "EditContext updated selection" (Context.selection context = (1, 3));
      Context.update_text context ~from:1 ~to_:3 Text.empty;
      check "EditContext updated text" (units (Context.text context) = [|65; 0xd800; 66; 0xdc00|]);
      let rect = Geometry.rect ~x:0. ~y:0. ~width:20. ~height:10. in
      Context.update_control_bounds context rect;
      Context.update_selection_bounds context rect;
      Context.update_character_bounds context ~from:0 [|rect|];
      Context.detach editor context;
      check "EditContext detached" (Array.length (attached context) = 0)

let test_observer document editor text =
  let delivered = ref [] in
  let observer = require "observer"
    (Observer.create editor (fun record -> delivered := record :: !delivered))
  in
  let node = Dom.node_of_element editor and text_node = Dom.node_of_text text in
  let extra = Dom.create_text document Text.empty |> Dom.node_of_text in
  Observer.start observer;
  Dom.set_text text (Text.of_js_string "edited");
  Dom.append_child node extra;
  Dom.set_attribute editor "data-editor" "true";
  let records = Observer.take_records observer in
  check "three mutation records" (Observer.length records = 3);
  let first = Observer.get records 0 in
  check "mutation target identity" (Dom.same_node (Observer.target first) text_node);
  (match Observer.change first, Observer.change (Observer.get records 1),
         Observer.change (Observer.get records 2) with
   | Character_data { old_value = Some old }, Child_list { added; previous = Some previous; _ },
     Attributes { name = "data-editor"; namespace = None } ->
       check "mutation old UTF-16" (units old = source_units);
       check "mutation sibling identity"
         (Dom.same_node previous text_node
          && Dom.same_node (require "added node" (Dom.node_list_get added 0)) extra)
   | _ -> failwith "mutation order or payload");
  Dom.remove_child node extra;
  Observer.stop observer;
  check "stop discards records" (Observer.length (Observer.take_records observer) = 0);
  Dom.remove_attribute editor "data-editor";
  Observer.start observer;
  Dom.set_text text source;
  Js.Promise.resolve ()
  |> Js.Promise.then_ (fun () ->
    Observer.stop observer;
    (match !delivered with
     | [batch] ->
         check "one live record on restart" (Observer.length batch = 1);
         (match Observer.change (Observer.get batch 0) with
          | Character_data { old_value = Some old } ->
              check "live delivery old value" (Text.to_js_string old = "edited")
          | _ -> failwith "expected character data in live delivery")
     | _ -> failwith "observer callback delivery");
    Js.Promise.resolve ())

let run () =
  let document = require "browser document" (Dom.global_document ()) in
  let body = require "browser body" (Dom.body document) |> Dom.node_of_element in
  let editor = add document body "div" in
  Dom.set_attribute editor "contenteditable" "true";
  let text = Dom.create_text document source in
  let parent = Dom.node_of_element editor in
  Dom.append_child parent (Dom.node_of_text text);
  test_roots document body;
  test_dom document parent text;
  test_selection_and_geometry document editor text;
  let dropped = test_input body editor text in
  test_edit_context editor;
  test_observer document editor text
  |> Js.Promise.then_ (fun () -> Input.read_file dropped)
  |> Js.Promise.then_ (fun text ->
    check "drop file contents" (Text.to_js_string text = "file payload");
    Js.Promise.resolve ())
