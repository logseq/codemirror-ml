(* Panel groups and the announcement region follow @codemirror/view 6.44.2
   panel.ts and editorview.ts (MIT, Marijn Haverbeke and contributors). *)

module View = Codemirror_ml_view
module Model = View.Panel_ui
module State_text = Codemirror_ml_state.Utf16

external value : Dom.element -> string = "value" [@@mel.get]
external set_value : Dom.element -> string -> unit = "value" [@@mel.set]
external checked : Dom.element -> bool = "checked" [@@mel.get]
external set_checked : Dom.element -> bool -> unit = "checked" [@@mel.set]
external select : Dom.element -> unit = "select" [@@mel.send]
external text_content : Dom.element -> string = "textContent" [@@mel.get]
external set_text_content : Dom.element -> string -> unit = "textContent" [@@mel.set]
external set_timeout : Dom.window -> (unit -> unit) -> int -> int = "setTimeout" [@@mel.send]
external clear_timeout : Dom.window -> int -> unit = "clearTimeout" [@@mel.send]

let node = Dom.node_of_element
let set = Dom.set_attribute
let listen element name = Input.listen (Dom.target_of_node (node element)) name

let native_string text =
  State_text.to_code_units text |> Utf16.of_code_units |> Result.get_ok
  |> Utf16.to_js_string

let state_string text =
  Utf16.of_js_string text |> Utf16.to_code_units |> State_text.of_code_units

let display_string text =
  match State_text.of_utf8_result text with
  | Ok text -> native_string text
  | Error _ -> text

let label element text =
  let text = display_string text in
  if text_content element <> text then set_text_content element text

let detach element =
  let element = node element in
  Option.iter (fun parent -> Dom.remove_child parent element) (Dom.parent element)

let same actual expected =
  match actual with Some actual -> Dom.same_node actual expected | None -> false

let arrange parent elements =
  let parent = node parent in
  ignore
    (List.fold_right
       (fun element next ->
         let element = node element in
         let in_position =
           same (Dom.parent element) parent
           && (match next with
               | None -> Option.is_none (Dom.next_sibling element)
               | Some next -> same (Dom.next_sibling element) next)
         in
         if not in_position then Dom.insert_before parent element ~before:next;
         Some element)
       elements None)

type control_key =
  | Text of string * bool | Checkbox of string * bool | Button of string
  | Icon of string | Submit of string | Label of string | Break of int

let control_key index : Model.control -> control_key = function
  | Text { name; _ } -> Text (name, false)
  | Commit_text { name; _ } -> Text (name, true)
  | Checkbox { name; _ } -> Checkbox (name, false)
  | Commit_checkbox { name; _ } -> Checkbox (name, true)
  | Button { name; _ } -> Button name
  | Icon_button { name; _ } -> Icon name
  | Submit_button { name; _ } -> Submit name
  | Label { field; _ } -> Label field
  | Break -> Break index

type control = {
  key : control_key;
  root : Dom.element;
  field : (string * Dom.element) option;
  configure : Model.control -> unit;
  listeners : Input.subscription list;
}

type panel = {
  root : Dom.element;
  body : Dom.element;
  field_id : string -> string;
  form : bool;
  mutable model : Model.t;
  mutable controls : control list;
  mutable listeners : Input.subscription list;
}

type t = {
  root : Dom.root;
  editor : Dom.element;
  scroller : Dom.element;
  document : Dom.document;
  keys : Key_event.t;
  view : unit -> View.Editor_view.t option;
  mutable panels : panel list;
  mutable top : Dom.element option;
  mutable bottom : Dom.element option;
  status : Dom.element;
  mutable clear_announcement : (unit -> unit) option;
}

let create ~root ~editor ~scroller ~keys ~view =
  let document = Dom.document_of_root root in
  let status = Dom.create_element document "div" in
  set status "class" "cm-announced";
  set status "aria-live" "polite";
  let children = node editor in
  Dom.insert_before children (node status) ~before:(Dom.first_child children);
  { root; editor; scroller; document; keys; view; panels = []; top = None;
    bottom = None; status; clear_announcement = None }

let emit panel event = panel.model.on_event event

let field_value controls name read =
  List.find_map
    (fun control ->
      match control.field with
      | Some (field, element) when field = name -> read control.key element
      | _ -> None)
    controls

let commit panel =
  let fields = panel.controls in
  let text name =
    field_value fields name (fun key input ->
        match key with Text _ -> Some (state_string (value input)) | _ -> None)
  and checked name =
    field_value fields name (fun key input ->
        match key with Checkbox _ -> Some (checked input) | _ -> None)
  in
  ignore (emit panel (Commit { text; checked }))

let control t panel key model =
  let make tag = Dom.create_element t.document tag in
  let create key root ?field ?(listeners = []) configure =
    { key; root; field; configure; listeners }
  in
  let control =
    match model with
    | Model.Text { name; value = initial; _ } | Model.Commit_text { name; value = initial; _ } ->
        let input = make "input" in
        set input "type" "text";
        set input "name" name;
        set input "id" (panel.field_id name);
        set input "class" "cm-textfield";
        if not panel.form then set input "form" "";
        if panel.form then set_value input (native_string initial);
        let changed _ =
          ignore (emit panel (Text_changed (name, state_string (value input))))
        in
        let listeners =
          let change = Input.plain "change" in
          match model with
          | Model.Commit_text _ ->
              [ listen input change (fun _ -> commit panel);
                listen input Input.keyup (fun _ -> commit panel) ]
          | _ ->
              [ listen input Input.input changed; listen input Input.keyup changed;
                listen input change changed ]
        in
        create key input ~field:(name, input)
          ~listeners
          (function
            | Model.Text { label; value = text; main; _ }
            | Model.Commit_text { label; value = text; main; _ } ->
                set input "aria-label" (display_string label);
                if not panel.form then set input "placeholder" (display_string label);
                if main then set input "main-field" "true"
                else Dom.remove_attribute input "main-field";
                if not panel.form then (
                  let text = native_string text in
                  if value input <> text then set_value input text)
            | _ -> ())
    | Model.Checkbox { name; _ } | Model.Commit_checkbox { name; _ } ->
        let wrapper = make "label" and input = make "input" in
        let caption = Dom.create_text t.document Utf16.empty in
        set input "type" "checkbox";
        set input "name" name;
        if not panel.form then set input "form" "";
        Dom.append_child (node wrapper) (node input);
        Dom.append_child (node wrapper) (Dom.node_of_text caption);
        create key wrapper ~field:(name, input)
          ~listeners:[ listen input (Input.plain "change") (fun _ ->
            match model with
            | Model.Commit_checkbox _ -> commit panel
            | _ -> ignore (emit panel (Checked (name, checked input)))) ]
          (function
            | Model.Checkbox { label; checked = next; _ }
            | Model.Commit_checkbox { label; checked = next; _ } ->
                let label = display_string label in
                if Utf16.to_js_string (Dom.text caption) <> label then
                  Dom.set_text caption (Utf16.of_js_string label);
                if checked input <> next then set_checked input next
            | _ -> ())
    | Model.Button { name; _ } | Model.Icon_button { name; _ } ->
        let button = make "button" in
        set button "type" "button";
        set button "name" name;
        (match key with
        | Button _ -> set button "class" "cm-button"
        | Icon _ when panel.form -> set button "class" "cm-dialog-close"
        | _ -> ());
        create key button ~field:(name, button)
          ~listeners:[ listen button (Input.plain "click") (fun event ->
            if emit panel (Click name) then Input.prevent_default event) ]
          (function
            | Model.Button { label = text; title; _ } ->
                label button text;
                (match title with
                | None -> Dom.remove_attribute button "title"
                | Some title -> set button "title" (display_string title))
            | Model.Icon_button { glyph; label = title; _ } ->
                label button glyph;
                set button "aria-label" (display_string title)
            | _ -> ())
    | Model.Submit_button { name; _ } ->
        let button = make "button" in
        set button "type" "submit";
        set button "name" name;
        set button "class" "cm-button";
        create key button ~field:(name, button) (function
          | Model.Submit_button { label = text; _ } -> label button text
          | _ -> ())
    | Model.Label { field; _ } ->
        let element = make "label" in
        set element "for" (panel.field_id field);
        create key element (function
          | Model.Label { label = text; _ } -> label element text
          | _ -> ())
    | Model.Break -> create key (make "br") (fun _ -> ())
  in
  control.configure model;
  control

let destroy_control (control : control) =
  List.iter Input.remove control.listeners;
  detach control.root

let find_field panel name =
  List.find_map
    (fun control ->
      match control.field with
      | Some (field, element) when field = name -> Some element
      | _ -> None)
    panel.controls

let read_form panel =
  List.iter
    (function
      | Model.Text { name; value = previous; _ } ->
          Option.iter
            (fun field ->
              let current = state_string (value field) in
              if not (State_text.equal previous current) then
                ignore (emit panel (Text_changed (name, current))))
            (find_field panel name)
      | _ -> ())
    panel.model.controls

let target_text panel event =
  Option.bind (Option.bind (Input.target event) Dom.node_of_target) (fun target ->
      List.find_map
        (fun control ->
          match (control.key, control.field) with
          | Text (_, commit), Some (name, field) when Dom.contains (node field) target ->
              Some (name, commit)
          | _ -> None)
        panel.controls)

let form_model (model : Model.t) =
  List.exists (function Model.Submit_button _ -> true | _ -> false) model.controls

let next_panel_id = ref 0

let make_panel t model =
  let form = form_model model in
  let root = Dom.create_element t.document "div" in
  let body = if form then Dom.create_element t.document "form" else root in
  if form then (
    set root "role" "dialog";
    Dom.append_child (node root) (node body));
  incr next_panel_id;
  let prefix = "cm-panel-" ^ string_of_int !next_panel_id ^ "-" in
  let panel =
    { root; body; field_id = (fun name -> prefix ^ name); form; model; controls = []; listeners = [] }
  in
let submit () =
    let fields = panel.controls in
    let read name =
      List.find_map
        (fun control ->
          match (control.key, control.field) with
          | Text (field, _), Some (_, input) when name = field ->
              Some (state_string (value input))
          | _ -> None)
        fields
    in
    if not (emit panel (Form_submit read)) then (
      read_form panel;
      ignore (emit panel Submit))
  in
  let keydown raw =
    if form then (
      (* View's dialog handler reads the legacy codes even for a composing or
         already-cancelled event. A name-only synthetic key does not submit. *)
      match Input.key_code raw with
      | 13 ->
          Input.prevent_default raw;
          submit ()
      | 27 ->
          Input.prevent_default raw;
          let event = Key_event.normalize t.keys raw in
          let event = { event with key = View.Keymap.key_of_name "Escape" } in
          ignore (emit panel (Key (Option.map fst (target_text panel raw), event)))
      | _ -> ())
    else
      let commit_panel =
        List.exists (function Model.Commit_text _ -> true | _ -> false) panel.model.controls
      in
      if commit_panel || not (Input.default_prevented raw || Input.is_composing raw) then (
        let event = Key_event.normalize t.keys raw in
        let cancelled =
          match (panel.model.scope, t.view ()) with
          | Some scope, Some view ->
              let result = View.Editor_view.run_scope_handlers ~scope view event in
              Key_event.apply result raw;
              result.prevent_default
          | _ -> false
        in
        if not cancelled then
          match target_text panel raw with
          | Some (name, true) when Input.key_code raw = 13 ->
              Input.prevent_default raw;
              let event = { event with key = View.Keymap.key_of_name "Enter" } in
              ignore (emit panel (Key (Some name, event)))
          | Some (_, true) when View.Keymap.key_name event.key = "Enter" -> ()
          | field ->
              if emit panel (Key (Option.map fst field, event)) then Input.prevent_default raw)
  in
  panel.listeners <-
    listen body Input.keydown keydown
    :: (if form then
          [ listen body (Input.plain "submit") (fun event ->
                Input.prevent_default event;
                submit ()) ]
        else []);
  panel

let update_panel t panel (model : Model.t) =
  let controls_changed = panel.model.controls <> model.controls || panel.controls = [] in
  if panel.model.class_name <> model.class_name || panel.controls = [] then
    set panel.root "class" ("cm-panel " ^ model.class_name);
  panel.model <- model;
  if controls_changed then (
    let pending = ref panel.controls in
    let controls =
      List.mapi
        (fun index item ->
          let key = control_key index item in
          match List.find_opt (fun existing -> existing.key = key) !pending with
          | None -> control t panel key item
          | Some existing ->
              pending := List.filter (fun candidate -> candidate != existing) !pending;
              existing.configure item;
              existing)
        model.controls
    in
    List.iter destroy_control !pending;
    let nodes controls = List.map (fun (control : control) -> control.root) controls in
    if panel.form then (
      let outside (control : control) = match control.key with Icon _ -> true | _ -> false in
      let outside, inside = List.partition outside controls in
      arrange panel.body (nodes inside);
      arrange panel.root (panel.body :: nodes outside))
    else arrange panel.root (nodes controls);
    panel.controls <- controls)

let destroy_panel panel =
  List.iter Input.remove panel.listeners;
  List.iter destroy_control panel.controls;
  detach panel.root

let sync_group t top previous panels =
  match (previous, panels) with
  | None, [] -> None
  | Some group, [] ->
      detach group;
      None
  | Some group, panels ->
      arrange group panels;
      Some group
  | None, panels ->
      let group = Dom.create_element t.document "div" in
      set group "class" (if top then "cm-panels cm-panels-top" else "cm-panels cm-panels-bottom");
      let before =
        let scroller = node t.scroller in
        if top && same (Dom.parent scroller) (node t.editor) then Some scroller
        else if top then Dom.first_child (node t.editor)
        else None
      in
      Dom.insert_before (node t.editor) (node group) ~before;
      arrange group panels;
      Some group

let sync t models =
  let pending = ref t.panels in
  t.panels <-
    List.map
      (fun (model : Model.t) ->
        let panel =
          match List.find_opt (fun panel -> panel.model.id = model.id && panel.form = form_model model) !pending with
          | None -> make_panel t model
          | Some panel ->
              pending := List.filter (fun candidate -> candidate != panel) !pending;
              panel
        in
        update_panel t panel model;
        panel)
      models;
  List.iter destroy_panel !pending;
  let top, bottom = List.partition (fun panel -> panel.model.top) t.panels in
  let elements = List.map (fun (panel : panel) -> panel.root) in
  t.top <- sync_group t true t.top (elements top);
  t.bottom <- sync_group t false t.bottom (elements bottom)

let find_panel t id = List.find_opt (fun panel -> panel.model.id = id) t.panels

let has_focus t ~field id =
  match (find_panel t id, Dom.active_element t.root) with
  | Some panel, Some active ->
      let owner =
        match field with None -> Some panel.root | Some name -> find_field panel name
      in
      Option.exists (fun owner -> Dom.contains (node owner) (node active)) owner
  | _ -> false

let focus t id ({ field; select = select_contents } : Model.focus) =
  Option.bind (find_panel t id) (fun panel -> find_field panel field)
  |> Option.iter (fun input ->
         Dom.focus ~prevent_scroll:true input;
         if select_contents then select input)

let announce t messages =
  Option.iter (fun cancel -> cancel ()) t.clear_announcement;
  set_text_content t.status "";
  t.clear_announcement <-
    Option.map
      (fun window ->
        let timer =
          set_timeout window (fun () ->
            t.clear_announcement <- None;
            set_text_content t.status "\u{00A0}") 200
        in
        fun () -> clear_timeout window timer)
      (Dom.window t.document);
  List.iter
    (fun message ->
      let item = Dom.create_element t.document "div" in
      set_text_content item (native_string message);
      Dom.append_child (node t.status) (node item))
    messages

let destroy t =
  sync t [];
  Option.iter (fun cancel -> cancel ()) t.clear_announcement;
  t.clear_announcement <- None;
  detach t.status
