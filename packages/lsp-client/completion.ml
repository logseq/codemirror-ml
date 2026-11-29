(* Adapted from CodeMirror LSP Client 6.3.1 completion.ts (MIT).
   Copyright (C) 2025 by Marijn Haverbeke <marijn@haverbeke.berlin> and others. *)

module State = Codemirror_ml_state
module Editor_state = State.Editor_state
module Transaction = State.Transaction
module Change = State.Change_set
module Desc = State.Change_desc
module Selection = State.Editor_selection
module Range = State.Selection_range
module Utf16 = State.Utf16
module View = Codemirror_ml_view
module Editor = View.Editor_view
module Autocomplete = Codemirror_ml_autocomplete.Completion
module Active = Codemirror_ml_autocomplete.State
module Filter = Codemirror_ml_autocomplete.Filter
module Snippet = Codemirror_ml_autocomplete.Snippet
module Rpc = Json_rpc

type editor = Editor.t
type documentation = { classes : string list; html : string }
type item = (editor, documentation) Autocomplete.t

type source =
  (Editor_state.t, editor, documentation, Change.t) Autocomplete.source

type source_result =
  (Editor_state.t, editor, documentation, Change.t) Autocomplete.source_result

type popup = {
  from : int;
  options : (item * Filter.span list) list;
  selected : int;
  documentation : documentation option;
  disabled : bool;
}

type host = {
  show : editor -> popup option -> unit;
  unicode : Filter.unicode;
  compare_completions : item -> item -> int;
  page_step : editor -> int option;
}

let units = Utf16.to_code_units
let utf16 = Utf16.of_code_units
let lowercase = Codemirror_unicode.Case.to_lowercase

let compare_units a b =
  let len_a = Array.length a and len_b = Array.length b in
  let rec compare_at i =
    if i = min len_a len_b then compare len_a len_b
    else
      let order = compare a.(i) b.(i) in
      if order = 0 then compare_at (i + 1) else order
  in
  compare_at 0

let default_host =
  {
    show = (fun _ _ -> ());
    page_step = (fun _ -> None);
    unicode =
      {
        lowercase = (fun text -> units (lowercase (utf16 text)));
        uppercase =
          Array.map (fun code ->
              if code >= 97 && code <= 122 then code - 32 else code);
      };
    compare_completions =
      (fun a b ->
        let a = Autocomplete.sort_label a and b = Autocomplete.sort_label b in
        let order =
          compare_units
            (lowercase (utf16 a) |> units)
            (lowercase (utf16 b) |> units)
        in
        if order = 0 then compare_units b a else order);
  }

let picked_completion = State.Annotation.define ()

let valid_for_config =
  State.Facet.define
    ~combine:(function [] -> None | first :: _ -> Some first)
    ()

let source_key = State.Typed_key.create ()

let source_extension source =
  let data = [ [ Editor_state.Language_data.Value (source_key, source) ] ] in
  State.Facet.of_ Editor_state.language_data (fun _ _ _ -> data)

let fields = function Rpc.Object fields -> fields | _ -> []
let field name entries = List.assoc_opt name entries
let string = function Rpc.String text -> Some text | _ -> None
let int = function Rpc.Int number -> Some number | _ -> None
let array = function Rpc.Array values -> Some values | _ -> None
let get name decode entries = Option.bind (field name entries) decode

let char_list name entries =
  get name array entries |> Option.map (List.filter_map string)

let decode_units text = Result.to_option (Text.decode text) |> Option.map units

let decoded_chars name entries =
  Option.map (List.filter_map decode_units) (char_list name entries)

let nonempty = function Some "" | None -> None | Some _ as value -> value

let kind = function
  | 1 -> Some "text"
  | 2 -> Some "method"
  | 3 -> Some "function"
  | 4 | 7 | 22 -> Some "class"
  | 5 | 10 -> Some "property"
  | 6 -> Some "variable"
  | 8 -> Some "interface"
  | 9 -> Some "namespace"
  | 11 | 14 -> Some "keyword"
  | 12 | 13 | 16 | 20 | 21 -> Some "constant"
  | 25 -> Some "type"
  | _ -> None

let edit ~from ~to_ insert =
  Change.Edit { from; to_ = Some to_; insert = Some insert }

let main state = Selection.main (Editor_state.selection state)
let cursor state = Range.from (main state)
let slice state ~from ~to_ = Editor_state.slice_doc state ~from ~to_ () |> units

let auto_range range =
  Autocomplete.{ anchor = Range.anchor range; head = Range.head range }

let state_range ~anchor ~head = Range.range ~anchor head

let insert_completion view picked text ~from ~to_ extra =
  let state = Editor.state view in
  let replacement = lazy (Editor_state.to_text state (utf16 text)) in
  let main = main state in
  let insertion =
    Autocomplete.insert_completion_text ~slice:(slice state)
      ~to_text:(fun _ -> State.Text.to_string (Lazy.force replacement) |> units)
      ~change_by_range:(fun update ->
        Editor_state.change_by_range state (fun range ->
            let result = update ~is_main:(range == main) (auto_range range) in
            let changes =
              Option.map
                (fun (edit_spec : Autocomplete.edit) ->
                  edit ~from:edit_spec.from ~to_:edit_spec.to_
                    (Change.Text (Lazy.force replacement)))
                result.edit
            in
            {
              Editor_state.range =
                state_range ~anchor:result.selection.anchor
                  ~head:result.selection.head;
              changes;
              effects = [];
            }))
      ~main:(auto_range main) text ~from ~to_
  in
  let specs =
    [
      insertion.changes;
      Transaction.spec ~changes:(Change.Specs extra)
        ~annotations:[ State.Annotation.of_ picked_completion picked ]
        ~scroll_into_view:insertion.scroll_into_view
        ~user_event:insertion.user_event ();
    ]
  in
  ignore (Editor.dispatch_specs view specs)

let map_snippet changes offset ~assoc ~mode:Snippet.Track_del =
  let assoc = match assoc with Snippet.Before -> -1 | Snippet.After -> 1 in
  Desc.map_pos_tracked changes offset ~assoc ~mode:Desc.Track_del

let snippet_effect =
  State.State_effect.define
    ~map:(fun value changes ->
      Some (Snippet.map_effect (map_snippet changes) value))
    ()

let snippet_selection ranges =
  Selection.create
    (List.map
       (fun Snippet.{ anchor; head } -> state_range ~anchor ~head)
       ranges)

let snippet_mark = View.Decoration.mark ~class_name:"cm-snippetField" ()

let snippet_field =
  State.State_field.define
    ~create:(fun _ -> None)
    ~update:(fun active tr ->
      let effects =
        List.filter_map
          (State.State_effect.get snippet_effect)
          (Transaction.effects tr)
      in
      let changes =
        if Transaction.doc_changed tr then
          Some (map_snippet (Change.desc (Transaction.changes tr)))
        else None
      in
      let selection =
        Option.map
          (fun selection ->
            List.map
              (fun range ->
                Snippet.{ anchor = Range.anchor range; head = Range.head range })
              (Selection.ranges selection))
          (Transaction.selection tr)
      in
      Snippet.update active ~effects ~changes ~selection)
    ~provide:(fun field ->
      State.Facet.from_map Editor.decorations field (fun active ->
          let ranges =
            match active with
            | None -> []
            | Some active ->
                Snippet.active_ranges active
                |> List.filter_map (fun (range : Snippet.field_range) ->
                    if range.from = range.to_ then None
                    else
                      Some
                        (View.Decoration.range snippet_mark ~from:range.from
                           ~to_:range.to_))
          in
          Editor.Static (View.Decoration.set ranges)))
    ()

let snippet_dispatch
    Snippet.{ selection; snippet_effect = value; scroll_into_view } =
  let selection = Option.map snippet_selection selection in
  let effects =
    Option.to_list (Option.map (State.State_effect.of_ snippet_effect) value)
  in
  (selection, effects, scroll_into_view)

let snippet_binding name action =
  let shortcut = View.Keymap.parse_shortcut name |> Result.get_ok in
  let command ~state ~dispatch =
    match action (Option.join (Editor_state.field_opt state snippet_field)) with
    | None -> false
    | Some update ->
        let selection, effects, scroll_into_view = snippet_dispatch update in
        dispatch
          (Editor_state.update state
             [ Transaction.spec ?selection ~effects ~scroll_into_view () ]);
        true
  in
  View.Keymap.state_binding ~key:shortcut
    ~run:(View.Keymap.state_command command)
    ()

let snippet_extension =
  State.Extension.group
    [
      State.State_field.extension snippet_field;
      State.Precedence.highest
        (State.Facet.of_ View.Keymap.keymap
           [
             snippet_binding "Tab" Snippet.next_field;
             snippet_binding "Shift-Tab" Snippet.prev_field;
             snippet_binding "Escape" Snippet.clear;
           ]);
    ]

let lsp_snippet text =
  let input = utf16 text and output = Buffer.create (Array.length text) in
  let digit code = code >= 48 && code <= 57 in
  let length = Utf16.length input in
  let append from to_ =
    Buffer.add_string output (Text.encode (Utf16.sub input from (to_ - from)))
  in
  let rec digits index =
    if index < length && digit (Utf16.get input index) then digits (index + 1)
    else index
  in
  let special index =
    if index + 1 >= length then false
    else
      let code = Utf16.get input index and next = Utf16.get input (index + 1) in
      (code = 92 && (next = 36 || next = 125 || next = 92))
      || (code = 36 && digit next)
  in
  let rec loop start index =
    if index = length then append start length
    else if not (special index) then loop start (index + 1)
    else (
      append start index;
      let next =
        if Utf16.get input index = 92 then (
          append (index + 1) (index + 2);
          index + 2)
        else
          let stop = digits (index + 1) in
          Buffer.add_string output "${";
          append (index + 1) stop;
          Buffer.add_char output '}';
          stop
      in
      loop next next)
  in
  loop 0 0;
  Snippet.parse (Option.get (decode_units (Buffer.contents output)))

let apply_snippet template view item ~from ~to_ =
  let state = Editor.state view in
  let line = State.Text.line_at (Editor_state.doc state) from in
  let module Indent = Codemirror_ml_language.Indent in
  let indent =
    Indent.state_indent_string state
      ~columns:(Indent.get_state_indent_unit state)
  in
  let main = main state in
  let application =
    Snippet.start template ~at:from ~to_ ~line_text:(units line.text)
      ~indent_unit:(units indent)
      ~main:Snippet.{ anchor = Range.anchor main; head = Range.head main }
      ~installed:(Option.is_some (Editor_state.field_opt state snippet_field))
      ~completion:(Some item)
  in
  let selection, effects, scroll_into_view =
    snippet_dispatch application.dispatch
  in
  let effects =
    if application.install_snippet then
      State.State_effect.of_ State.State_effect.append_config snippet_extension
      :: effects
    else effects
  in
  let r = application.replacement in
  let insert = Change.Text (State.Text.of_lines (List.map utf16 r.insert)) in
  let changes = edit ~from:r.replace_from ~to_:r.replace_to insert in
  ignore
    (Editor.dispatch_specs view
       [
         Transaction.spec ~changes ?selection ~effects ~scroll_into_view
           ~annotations:[ State.Annotation.of_ picked_completion item ]
           ~user_event:"input.complete" ();
       ])

type additional = { from : int; to_ : int; text : Utf16.t }

let apply_additional edits text mapped view item ~from ~to_ =
  let extra =
    List.filter_map
      (fun edit_spec ->
        let insertion = Change.String edit_spec.text in
        match mapped with
        | None -> Some (edit ~from:edit_spec.from ~to_:edit_spec.to_ insertion)
        | Some changes ->
            if
              Desc.touches_range changes ~from:edit_spec.from ~to_:edit_spec.to_
                ()
              <> Desc.Untouched
            then None
            else
              let from = Desc.map_pos changes ~assoc:1 edit_spec.from in
              Some
                (edit ~from
                   ~to_:(from + edit_spec.to_ - edit_spec.from)
                   insertion))
      edits
  in
  insert_completion view item text ~from ~to_ extra

let rec result_mapper mapped extra (result : source_result) changes =
  let change = Change.desc changes in
  let mapped =
    Some
      (match mapped with
      | None -> change
      | Some prev -> Desc.compose prev change)
  in
  let options =
    List.map2
      (fun item extra ->
        match extra with
        | None -> item
        | Some (edits, text) ->
            {
              item with
              Autocomplete.apply = Custom (apply_additional edits text mapped);
            })
      result.options extra
  in
  Some { result with options; map = Some (result_mapper mapped extra) }

let identifier code =
  (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || code = 95

let word code = identifier code || (code >= 48 && code <= 57)

let rec prefix_end text at =
  if at = Array.length text || word text.(at) then at
  else prefix_end text (at + 1)

let default_valid_for inserts =
  let step = (List.length inserts + 49) / 50 in
  let prefixes =
    List.mapi
      (fun i text ->
        if i mod step <> 0 then None
        else
          let end_ = prefix_end text 0 in
          if end_ = 0 then None else Some (Array.sub text 0 end_))
      inserts
    |> List.filter_map Fun.id |> List.sort_uniq compare
  in
  fun text ~from:_ ~to_:_ _ ->
    let end_ = prefix_end text 0 in
    let rec all_word i =
      i = Array.length text || (word text.(i) && all_word (i + 1))
    in
    (end_ = 0 || List.mem (Array.sub text 0 end_) prefixes) && all_word end_

let edit_range json =
  let entries = fields json in
  let range =
    match field "range" entries with
    | Some range -> range
    | None -> Option.value ~default:json (field "insert" entries)
  in
  Result.to_option (Protocol.decode_range range)

let result_range state pos defaults items =
  match items with
  | [] -> (pos, pos)
  | first :: _ -> (
      let range =
        match get "editRange" edit_range defaults with
        | Some _ as range -> range
        | None -> get "textEdit" edit_range first
      in
      match range with
      | Some range ->
          let doc = Editor_state.doc state in
          let line = State.Text.line_bounds_at doc pos in
          let clamped character =
            line.from
            + min (State.Text.length doc - line.from) (max 0 character)
          in
          let from = clamped range.start.character in
          (from, max from (clamped range.end_.character))
      | None -> (
          match Editor_state.word_at state pos with
          | None -> (pos, pos)
          | Some word -> (Range.from word, Range.to_ word)))

let completion_info plugin doc _ =
  let classes = [ "cm-lsp-documentation"; "cm-lsp-completion-documentation" ] in
  let node = { classes; html = Plugin.doc_to_html plugin doc } in
  Autocomplete.Immediate (Some Autocomplete.{ node; destroy = None })

let insertion_text entry =
  List.find_map
    (fun value -> Option.bind (nonempty value) decode_units)
    [
      get "textEdit" (fun edit -> get "newText" string (fields edit)) entry;
      get "textEditText" string entry;
      get "insertText" string entry;
      get "label" string entry;
    ]
  |> Option.value ~default:[||]

let option_of_item plugin state defaults entry =
  let ( let* ) = Option.bind in
  let* actual_label = get "label" string entry in
  let* display_label = decode_units actual_label in
  let label =
    Option.bind (nonempty (get "filterText" string entry)) decode_units
    |> Option.value ~default:display_label
  in
  let text = insertion_text entry in
  let format =
    match get "insertTextFormat" int entry with
    | None -> get "insertTextFormat" int defaults
    | Some _ as format -> format
  in
  let additional =
    if format = Some 2 then None
    else
      get "additionalTextEdits" array entry
      |> Option.map
           (List.filter_map (fun json ->
                let* edit = Result.to_option (Protocol.decode_text_edit json) in
                let doc = Editor_state.doc state in
                let* from =
                  Pos.from_position_checked Plugin.positions doc
                    edit.range.start
                in
                let* to_ =
                  Pos.from_position_checked Plugin.positions doc edit.range.end_
                in
                let* text = Result.to_option (Text.decode edit.new_text) in
                if from > to_ then None else Some { from; to_; text }))
  in
  let apply =
    match additional with
    | Some edits -> Autocomplete.Custom (apply_additional edits text None)
    | None when format = Some 2 ->
        Custom
          (fun view item ~from ~to_ ->
            apply_snippet (lsp_snippet text) view item ~from ~to_)
    | None when label <> text -> Insert_text text
    | None -> Default_label
  in
  let info =
    get "documentation"
      (function
        | Rpc.String "" -> None
        | doc -> Result.to_option (Text.decode_markup doc))
      entry
    |> Option.map (fun doc -> Autocomplete.Render (completion_info plugin doc))
  in
  let detail =
    Option.bind (nonempty (get "detail" string entry)) decode_units
  in
  let sort_text =
    Option.bind (nonempty (get "sortText" string entry)) decode_units
  in
  let kind =
    Option.bind (Option.bind (get "kind" int entry) kind) decode_units
  in
  let commit_characters = decoded_chars "commitCharacters" entry in
  let option =
    Autocomplete.make ~display_label ?detail ?sort_text ?kind ?info ~apply
      ?commit_characters label
  in
  Some (option, Option.map (fun edits -> (edits, text)) additional, text)

let make_result plugin (context : (_, _) Autocomplete.context)
    (items, defaults, incomplete) =
  let from, to_ = result_range context.state context.pos defaults items in
  let options =
    List.filter_map (option_of_item plugin context.state defaults) items
  in
  let options, extra, inserts =
    List.fold_left
      (fun (options, extras, texts) (option, extra, text) ->
        (option :: options, extra :: extras, text :: texts))
      ([], [], []) options
    |> fun (options, extras, texts) ->
    (List.rev options, List.rev extras, List.rev texts)
  in
  let valid_for =
    if incomplete then None
    else
      Some
        (match Editor_state.facet context.state valid_for_config with
        | Some valid -> valid
        | None -> default_valid_for inserts)
  in
  let map =
    if List.exists Option.is_some extra then Some (result_mapper None extra)
    else None
  in
  Autocomplete.result ~from ~to_ ?valid_for ?map
    ?commit_characters:(decoded_chars "commitCharacters" defaults)
    options

let completion_request =
  Protocol.request "textDocument/completion" ~encode:Option.some
    ~decode:(function
    | Rpc.Null -> Ok None
    | Rpc.Array items -> Ok (Some (List.map fields items, [], false))
    | Rpc.Object entries -> (
        match get "items" array entries with
        | None -> Error "Invalid completion list items"
        | Some items ->
            let defaults =
              Option.fold ~none:[] ~some:fields (field "itemDefaults" entries)
            in
            Ok
              (Some
                 ( List.map fields items,
                   defaults,
                   field "isIncomplete" entries = Some (Rpc.Bool true) )))
    | _ -> Error "Invalid completion result")

let trigger plugin (context : (_, _) Autocomplete.context) =
  let invoked = Rpc.Object [ ("triggerKind", Rpc.Int 1) ] in
  if context.activation = Autocomplete.Explicit then Some invoked
  else if context.pos = 0 then None
  else
    let text =
      Editor_state.slice_doc context.state ~from:(context.pos - 1)
        ~to_:context.pos ()
    in
    let character = Text.encode text in
    let triggers =
      Option.bind
        (Client.server_capabilities (Plugin.client plugin))
        (fun caps ->
          Option.bind
            (field "completionProvider" (Protocol.capability_fields caps))
            (fun provider -> char_list "triggerCharacters" (fields provider)))
      |> Option.value ~default:[]
    in
    if List.mem character triggers then
      Some
        (Rpc.Object
           [
             ("triggerKind", Rpc.Int 2);
             ("triggerCharacter", Rpc.String character);
           ])
    else if identifier (Utf16.get text 0) then Some invoked
    else None

let server_completion_source : source =
 fun context ->
  let params =
    let ( let* ) = Option.bind in
    let* plugin = Option.bind context.view Plugin.get in
    if Plugin.has_capability plugin "completionProvider" = Some false then None
    else
      let* trigger = trigger plugin context in
      let* position =
        Plugin.to_position
          ~doc:(Editor_state.doc context.state)
          plugin context.pos
      in
      Some
        ( plugin,
          Rpc.Object
            [
              ("position", Protocol.encode_position position);
              ("textDocument", Protocol.text_document (Plugin.uri plugin));
              ("context", trigger);
            ] )
  in
  match params with
  | None -> Autocomplete.Immediate None
  | Some (plugin, params) ->
      Autocomplete.Async
        (fun resolve ->
          if context.aborted () || not (Plugin.alive plugin) then
            resolve (Ok None)
          else
            let client = Plugin.client plugin in
            Client.sync client;
            let request =
              Client.request client completion_request params (function
                | _ when context.aborted () || not (Plugin.alive plugin) ->
                    resolve (Ok None)
                | Ok result ->
                    resolve
                      (Ok (Option.map (make_result plugin context) result))
                | Error (Client.Server_error { code = -32800; _ }) ->
                    resolve (Ok None)
                | Error error ->
                    Plugin.report_error plugin "textDocument/completion" error;
                    resolve (Ok None))
            in
            context.on_abort ~on_doc_change:false (fun () ->
                Client.cancel_request client request))

type active = (Editor_state.t, editor, documentation, Change.t) Active.active

type running = {
  mutable abort : (unit -> unit) list;
  mutable aborted : bool;
  mutable abort_on_edit : bool;
  mutable updates : (Editor_state.t, Change.t) Active.transaction list;
  mutable update_count : int;
  start_time : float;
}

type slot = {
  source : source;
  mutable active : active;
  mutable running : running option;
}

type dialog = {
  anchor : int;
  options : (slot, editor, documentation) Active.ranked array;
  selected : int;
  disabled : bool;
}

type config = {
  override : bool;
  activate_on_typing : bool;
  typing_delay : int;
  interaction_delay : int;
  host : host;
}

type integration = {
  view : editor;
  config : config;
  mutable slots : slot list;
  mutable cancel_timer : (unit -> unit) option;
  mutable pending_start : bool;
  mutable interact_at : float;
  mutable dialog : dialog option;
  mutable info_item : item option;
  mutable info_request : unit ref;
  mutable info_contents : documentation Autocomplete.info_content option;
  mutable detach : (Plugin.t * (unit -> unit)) option;
}

type command = Start | Close | Select of int

let command_effect : command State.State_effect.key =
  State.State_effect.define ()

let selected dialog = dialog.options.(dialog.selected)

let dispose_info = function
  | None -> ()
  | Some (info : documentation Autocomplete.info_content) ->
      Option.iter (fun destroy -> destroy ()) info.destroy

let show integration =
  integration.config.host.show integration.view
    (Option.map
       (fun dialog ->
         {
           from = dialog.anchor;
           options =
             Array.to_list dialog.options
             |> List.map (fun row -> (row.Active.completion, row.highlights));
           documentation =
             Option.map
               (fun (info : documentation Autocomplete.info_content) ->
                 info.node)
               integration.info_contents;
           selected = dialog.selected;
           disabled = dialog.disabled;
         })
       integration.dialog)

let source_exception integration exn =
  let sinks =
    Editor_state.facet (Editor.state integration.view) Editor.exception_sink
  in
  List.iter (fun sink -> sink exn) sinks

let set_dialog integration next =
  let previous = integration.dialog in
  integration.dialog <- next;
  (match (previous, next) with
  | None, Some _ ->
      integration.interact_at <-
        Editor.now_ms integration.view
        +. float_of_int integration.config.interaction_delay
  | _ -> ());
  let item = Option.map (fun dialog -> (selected dialog).completion) next in
  let changed =
    match (item, integration.info_item) with
    | Some a, Some b -> a != b
    | None, None -> false
    | _ -> true
  in
  if changed then (
    let request = ref () in
    integration.info_request <- request;
    dispose_info integration.info_contents;
    integration.info_contents <- None;
    integration.info_item <- item;
    Option.iter
      (fun item ->
        let accept info =
          if integration.info_request == request then (
            integration.info_contents <- info;
            show integration)
          else dispose_info info
        in
        match item.Autocomplete.info with
        | None -> ()
        | Some (Text text) ->
            let html = Text.escape_html (Text.encode (utf16 text)) in
            integration.info_contents <-
              Some
                Autocomplete.{ node = { classes = []; html }; destroy = None }
        | Some (Render render) -> (
            match render item with
            | Immediate info -> integration.info_contents <- info
            | Async run ->
                run (function
                  | Ok info -> accept info
                  | Error error -> source_exception integration error)))
      item);
  Option.iter
    (fun _ -> show integration)
    (match next with None -> previous | Some _ -> next)

let pending slot =
  match slot.active with Active.Pending _ -> true | _ -> false

let ready slot =
  match slot.active with Active.Ready result -> Some result | _ -> None

let update_dialog integration ~published =
  let pending = List.exists pending integration.slots in
  let keep_disabled () =
    Option.map
      (fun dialog -> { dialog with disabled = true })
      integration.dialog
  in
  let next =
    if pending && (not published) && Option.is_some integration.dialog then
      keep_disabled ()
    else
      let state = Editor.state integration.view in
      let inputs =
        List.filter_map
          (fun slot ->
            Option.map
              (fun result ->
                let from, to_ = Active.active_range result in
                let data = Active.active_result result in
                Active.
                  {
                    source = slot;
                    result = data;
                    pattern = slice state ~from ~to_;
                  })
              (ready slot))
          integration.slots
      in
      let host = integration.config.host in
      match
        Active.rank ~unicode:host.unicode ~strict:false
          ~compare_completions:host.compare_completions inputs
      with
      | [] -> if pending then keep_disabled () else None
      | ranked ->
          let options = Array.of_list ranked in
          let anchor =
            List.fold_left
              (fun from slot ->
                match ready slot with
                | None -> from
                | Some result -> min from (fst (Active.active_range result)))
              max_int integration.slots
          in
          let selected =
            match integration.dialog with
            | Some dialog when dialog.selected <> 0 ->
                let item = (selected dialog).completion in
                let rec find i =
                  if i = Array.length options then 0
                  else if options.(i).completion == item then i
                  else find (i + 1)
                in
                find 0
            | _ -> 0
          in
          Some { anchor; options; selected; disabled = false }
  in
  (match
     Active.clear_unmatched ~has_dialog:(Option.is_some next)
       (List.map (fun slot -> slot.active) integration.slots)
   with
  | active ->
      List.iter2
        (fun slot state -> slot.active <- state)
        integration.slots active);
  set_dialog integration next

let cancel_query integration slot =
  match slot.running with
  | None -> ()
  | Some query ->
      slot.running <- None;
      query.aborted <- true;
      let abort = query.abort in
      query.abort <- [];
      List.iter
        (fun cancel ->
          try cancel () with exn -> source_exception integration exn)
        (List.rev abort)

let cancel_timer integration =
  Option.iter (fun cancel -> cancel ()) integration.cancel_timer;
  integration.cancel_timer <- None

let clear integration =
  cancel_timer integration;
  integration.pending_start <- false;
  List.iter
    (fun (slot : slot) ->
      cancel_query integration slot;
      slot.active <- Active.Inactive)
    integration.slots;
  set_dialog integration None

let transactions config tr =
  let state_after = Transaction.state tr in
  let changes = Transaction.changes tr in
  let doc_changed = Transaction.doc_changed tr in
  let user_interaction =
    if Transaction.is_user_event tr "input.type" then
      Active.Typing { activate = config.activate_on_typing }
    else if Transaction.is_user_event tr "delete.backward" then Backspace
    else if Option.is_some (Transaction.selection tr) then
      Reset { activate = false }
    else Other
  in
  let map_pos bias pos =
    let assoc =
      match bias with Active.Default_association -> -1 | Active.After -> 1
    in
    Change.map_pos changes ~assoc pos
  in
  Active.
    {
      state_after;
      changes;
      doc_changed;
      interaction = user_interaction;
      slice;
      map_pos;
      cursor_before = cursor (Transaction.start_state tr);
      cursor_after = cursor state_after;
      touches =
        (fun ~from ~to_ ->
          Change.touches_range changes ~from ~to_ () <> Desc.Untouched);
    }

let apply_transaction integration tr =
  let update = transactions integration.config tr in
  integration.dialog <-
    Option.map
      (fun dialog ->
        { dialog with anchor = Change.map_pos update.changes dialog.anchor })
      integration.dialog;
  let was_active =
    List.exists (fun slot -> slot.active <> Active.Inactive) integration.slots
  in
  let state = update.state_after in
  let previous = integration.slots in
  let sources =
    if integration.config.override then [ server_completion_source ]
    else Editor_state.language_data_at state source_key (cursor state)
  in
  let slots =
    List.fold_left
      (fun slots source ->
        if List.exists (fun slot -> slot.source == source) slots then slots
        else
          let slot =
            match
              List.find_opt (fun slot -> slot.source == source) previous
            with
            | Some slot -> slot
            | None ->
                {
                  source;
                  active =
                    (if was_active then Active.Pending Implicit
                     else Active.Inactive);
                  running = None;
                }
          in
          slot :: slots)
      [] sources
    |> List.rev
  in
  List.iter
    (fun slot ->
      if not (List.exists (fun current -> current == slot) slots) then
        cancel_query integration slot)
    previous;
  integration.slots <- slots;
  List.iter
    (fun slot ->
      slot.active <- Active.update_active update slot.active;
      Option.iter
        (fun query ->
          let reset =
            match update.interaction with
            | Reset _ -> true
            | Other -> update.doc_changed
            | Typing _ | Backspace -> false
          in
          if
            reset
            || (query.abort_on_edit && update.doc_changed)
            || query.update_count >= 50
               && Editor.now_ms integration.view -. query.start_time > 1000.
          then cancel_query integration slot
          else if
            update.doc_changed || Option.is_some (Transaction.selection tr)
          then (
            query.updates <- update :: query.updates;
            query.update_count <- query.update_count + 1))
        slot.running)
    slots

let rec schedule_queries integration =
  cancel_timer integration;
  if
    List.exists
      (fun slot -> pending slot && Option.is_none slot.running)
      integration.slots
  then
    Option.iter
      (fun plugin ->
        let delay =
          if integration.pending_start then 50
          else integration.config.typing_delay
        in
        let cancel =
          Plugin.after plugin ~ms:delay (fun () ->
              integration.cancel_timer <- None;
              integration.pending_start <- false;
              List.iter
                (fun slot ->
                  match (slot.active, slot.running) with
                  | Active.Pending activation, None ->
                      run_query integration plugin slot activation
                  | _ -> ())
                integration.slots)
        in
        integration.cancel_timer <- Some cancel)
      (Plugin.get integration.view)

and run_query integration plugin slot activation =
  let state = Editor.state integration.view in
  let pos = cursor state in
  let query =
    {
      abort = [];
      aborted = false;
      abort_on_edit = false;
      updates = [];
      update_count = 0;
      start_time = Editor.now_ms integration.view;
    }
  in
  slot.running <- Some query;
  let on_abort ~on_doc_change cancel =
    if query.aborted then cancel ()
    else (
      query.abort_on_edit <- query.abort_on_edit || on_doc_change;
      query.abort <- cancel :: query.abort)
  in
  let context =
    Autocomplete.
      {
        state;
        pos;
        activation;
        view = Some integration.view;
        aborted = (fun () -> query.aborted);
        on_abort;
      }
  in
  let resolve result =
    if
      (not query.aborted) && Plugin.alive plugin
      && Option.fold ~none:false ~some:(( == ) query) slot.running
    then (
      slot.running <- None;
      query.abort <- [];
      let replay initial =
        List.fold_left
          (fun active tr -> Active.update_active tr active)
          initial (List.rev query.updates)
      in
      (match result with
      | Ok (Some data) -> (
          match
            replay
              (Active.Ready (Active.receive ~activation ~query_pos:pos data))
          with
          | Active.Ready _ as ready -> slot.active <- ready
          | _ -> ())
      | Ok None -> (
          match replay Active.Inactive with
          | Active.Inactive when pending slot -> slot.active <- Active.Inactive
          | _ -> ())
      | Error exn ->
          slot.active <- Active.Inactive;
          source_exception integration exn);
      query.updates <- [];
      update_dialog integration ~published:true;
      if Option.is_none integration.cancel_timer then
        schedule_queries integration)
  in
  try
    match slot.source context with
    | Immediate result -> resolve (Ok result)
    | Async run -> run resolve
  with exn -> resolve (Error exn)

let watch_plugin integration =
  match (integration.detach, Plugin.get integration.view) with
  | Some (old, _), Some plugin when old == plugin -> ()
  | previous, plugin ->
      Option.iter (fun (_, detach) -> detach ()) previous;
      integration.detach <-
        Option.map
          (fun plugin ->
            (plugin, Plugin.on_destroy plugin (fun () -> clear integration)))
          plugin

let update_integration integration update =
  watch_plugin integration;
  let tr = View.View_update.transactions update in
  let command =
    List.concat_map Transaction.effects tr
    |> List.filter_map (State.State_effect.get command_effect)
    |> List.rev
    |> function
    | [] -> None
    | cmd :: _ -> Some cmd
  in
  let before = List.map (fun slot -> slot.active) integration.slots in
  List.iter (apply_transaction integration) tr;
  match command with
  | Some Close -> clear integration
  | Some Start ->
      integration.pending_start <- true;
      List.iter
        (fun slot ->
          cancel_query integration slot;
          slot.active <- Active.Pending Explicit)
        integration.slots;
      update_dialog integration ~published:false;
      schedule_queries integration
  | Some (Select selected) ->
      Option.iter
        (fun (dialog : dialog) ->
          if 0 <= selected && selected < Array.length dialog.options then
            set_dialog integration (Some { dialog with selected }))
        integration.dialog
  | None ->
      let selection_set = View.View_update.selection_set update in
      let doc_changed = View.View_update.doc_changed update in
      if selection_set || doc_changed then (
        let current = List.map (fun slot -> slot.active) integration.slots in
        let changes = View.View_update.changes update in
        let touches ~from ~to_ =
          Change.touches_range changes ~from ~to_ () <> Desc.Untouched
        in
        if
          Active.needs_rerank ~selection_set ~published:false ~touches
            ~previous:before ~current
          || Option.fold ~none:false
               ~some:(fun dialog ->
                 dialog.disabled <> List.exists pending integration.slots)
               integration.dialog
        then update_dialog integration ~published:false
        else Option.iter (fun _ -> show integration) integration.dialog;
        schedule_queries integration)

let integration_plugin =
  let spec =
    {
      View.View_plugin.default_spec with
      update = update_integration;
      destroy =
        (fun integration ->
          Option.iter (fun (_, detach) -> detach ()) integration.detach;
          integration.detach <- None;
          clear integration);
    }
  in
  Editor.Plugin.define ~spec (fun view config ->
      {
        view;
        config;
        slots = [];
        cancel_timer = None;
        pending_start = false;
        interact_at = 0.;
        dialog = None;
        info_item = None;
        info_request = ref ();
        info_contents = None;
        detach = None;
      })

let integration view = Editor.plugin view integration_plugin

let current_completions view =
  let open Option in
  bind (integration view) (fun integration -> integration.dialog)
  |> fold ~none:[] ~some:(fun dialog ->
      Array.to_list dialog.options
      |> List.map (fun row -> row.Active.completion))

let dispatch_command view value =
  Editor.dispatch_specs view
    [
      Transaction.spec
        ~effects:[ State.State_effect.of_ command_effect value ]
        ();
    ]
  = Ok ()

let start_completion view =
  Option.is_some (integration view) && dispatch_command view Start

let close_completion view =
  Option.fold ~none:false
    ~some:(fun integration ->
      List.exists (fun slot -> slot.active <> Active.Inactive) integration.slots
      && dispatch_command view Close)
    (integration view)

let with_dialog view ~wait f =
  Option.fold ~none:false
    ~some:(fun integration ->
      ((not wait) || Editor.now_ms view >= integration.interact_at)
      && Option.fold ~none:false
           ~some:(fun dialog -> (not dialog.disabled) && f integration dialog)
           integration.dialog)
    (integration view)

let move_completion_selection ?(by = `Option) ~forward view =
  with_dialog view ~wait:true (fun integration dialog ->
      let last = Array.length dialog.options - 1 in
      let direction = if forward then 1 else -1 in
      let selected =
        match by with
        | `Option ->
            let next = dialog.selected + direction in
            if next < 0 then last else if next > last then 0 else next
        | `Page ->
            let step =
              match integration.config.host.page_step view with
              | None -> 1
              | Some n -> min (last + 1) (max 2 n)
            in
            max 0 (min last (dialog.selected + (direction * step)))
      in
      dispatch_command view (Select selected))

let apply_row view row result =
  let item = row.Active.completion in
  let from, to_ = Active.active_range result in
  Active.apply_to_range ~view ~from ~to_ item
    ~insert:(fun text ~from ~to_ ~picked ->
      insert_completion view picked text ~from ~to_ []);
  true

let apply_index view (dialog : dialog) index =
  if
    Editor_state.read_only (Editor.state view)
    || index < 0
    || index >= Array.length dialog.options
  then false
  else
    let row = dialog.options.(index) in
    Option.fold ~none:false ~some:(apply_row view row) (ready row.source)

let accept_completion_at view index =
  with_dialog view ~wait:true (fun _ dialog -> apply_index view dialog index)

let accept_completion view =
  with_dialog view ~wait:true (fun _ dialog ->
      apply_index view dialog dialog.selected)

let commit_completion view ~character =
  Array.length character = 1
  && with_dialog view ~wait:false (fun _ dialog ->
      let row = selected dialog in
      Option.fold ~none:false
        ~some:(fun result ->
          let chars =
            Autocomplete.effective_commit_characters row.completion
              (Active.active_result result)
          in
          List.mem character chars && apply_index view dialog dialog.selected)
        (ready row.source))

let commit_key =
  Editor.event_observers
    [
      ( "keydown",
        fun view event ->
          match View.View_event.get View.View_event.keyboard event with
          | Some key ->
              let modifiers = key.View.Keymap.modifiers in
              if
                ((not modifiers.ctrl)
                || (Editor.keyboard_platform view = Windows && modifiers.alt))
                && not modifiers.meta
              then
                Option.iter
                  (fun character -> ignore (commit_completion view ~character))
                  (decode_units (View.Keymap.key_name key.key))
          | None -> () );
    ]

let completion_keys =
  Plugin.keymap
    [
      ("Ctrl-Space", start_completion);
      ("Escape", close_completion);
      ("ArrowDown", move_completion_selection ~by:`Option ~forward:true);
      ("ArrowUp", move_completion_selection ~by:`Option ~forward:false);
      ("PageDown", move_completion_selection ~by:`Page ~forward:true);
      ("PageUp", move_completion_selection ~by:`Page ~forward:false);
      ("Enter", accept_completion);
    ]

let mac_keys =
  Editor.event_handlers
    [
      ( "keydown",
        fun view event ->
          match View.View_event.get View.View_event.keyboard event with
          | Some key when Editor.keyboard_platform view = Mac ->
              let modifiers = key.View.Keymap.modifiers in
              (* Option may produce a dead key. Match these shortcuts by their
                 base key when the host provides it. *)
              let name =
                View.Keymap.key_name
                  (Option.value ~default:key.key key.base_key)
              in
              modifiers.alt
              && (not (modifiers.shift || modifiers.meta || modifiers.ctrl))
              && (name = "i" || name = "`")
              && start_completion view
          | _ -> false );
    ]

let server_completion ?(override = false) ?valid_for
    ?(activate_on_typing = true) ?(activate_on_typing_delay = 100)
    ?(interaction_delay = 75) ?(host = default_host) () =
  let config =
    {
      override;
      activate_on_typing;
      typing_delay = max 0 activate_on_typing_delay;
      interaction_delay = max 0 interaction_delay;
      host;
    }
  in
  State.Extension.group
    [
      (if override then State.Extension.empty
       else source_extension server_completion_source);
      (match valid_for with
      | None -> State.Extension.empty
      | Some valid -> State.Facet.of_ valid_for_config valid);
      Editor.Plugin.of_ integration_plugin config;
      State.Precedence.highest commit_key;
      State.Precedence.highest completion_keys;
      State.Precedence.highest mac_keys;
    ]
