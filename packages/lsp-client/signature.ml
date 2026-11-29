(* Port of @codemirror/lsp-client 6.3.1, src/signature.ts.
   Copyright (C) 2025 by Marijn Haverbeke and others. MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Utf16 = State.Utf16
module Change = State.Change_set
open Json_rpc

type parameter_label = Literal of Utf16.t | Offsets of int * int

type signature = {
  label : Utf16.t;
  parameters : parameter_label array;
  active_parameter : int option;
  documentation : Text.markup option;
}

type data = {
  signatures : signature array;
  active_signature : int option;
  active_parameter : int option;
  wire : json;
}

let ( let* ) = Result.bind

let decode_optional decode fields field =
  match List.assoc_opt field fields with
  | None | Some Null -> Ok None
  | Some value -> Result.map Option.some (decode value)

let decode_index = function
  | Int index when index >= 0 -> Ok index
  | _ -> Error "Expected a nonnegative signature-help index"

let decode_array decode = function
  | Array values ->
      let rec loop acc = function
        | [] -> Ok (Array.of_list (List.rev acc))
        | value :: rest ->
            let* item = decode value in
            loop (item :: acc) rest
      in
      loop [] values
  | _ -> Error "Expected a signature-help array"

let decode_parameter = function
  | Object fields -> (
      match List.assoc_opt "label" fields with
      | Some (String label) ->
          Result.map (fun text -> Literal text) (Text.decode label)
      | Some (Array [ Int from; Int to_ ]) when from >= 0 && to_ >= from ->
          Ok (Offsets (from, to_))
      | _ -> Error "Expected a signature parameter label")
  | _ -> Error "Expected a signature parameter object"

let decode_signature = function
  | Object fields -> (
      match List.assoc_opt "label" fields with
      | Some (String label) ->
          let* label = Text.decode label in
          let* parameters =
            decode_optional (decode_array decode_parameter) fields "parameters"
          in
          let* active_parameter =
            decode_optional decode_index fields "activeParameter"
          in
          let* documentation =
            decode_optional Text.decode_markup fields "documentation"
          in
          Ok
            {
              label;
              parameters = Option.value parameters ~default:[||];
              active_parameter;
              documentation;
            }
      | _ -> Error "Expected a signature label")
  | _ -> Error "Expected a signature object"

type trigger = Invoked | Typed of string | Content_change

let request =
  Protocol.request "textDocument/signatureHelp"
    ~encode:(fun (uri, position, trigger, previous) ->
      let kind, character =
        match trigger with
        | Invoked -> (1, [])
        | Typed value -> (2, [ ("triggerCharacter", String value) ])
        | Content_change -> (3, [])
      in
      let active =
        match previous with
        | None -> []
        | Some data -> [ ("activeSignatureHelp", data.wire) ]
      in
      let context =
        [
          ("triggerKind", Int kind);
          ("isRetrigger", Bool (Option.is_some previous));
        ]
        @ character @ active
      in
      Some
        (Object
           [
             ("context", Object context);
             ("position", Protocol.encode_position position);
             ("textDocument", Protocol.text_document uri);
           ]))
    ~decode:(function
      | Null -> Ok None
      | Object fields as wire -> (
          match List.assoc_opt "signatures" fields with
          | Some value ->
              let* signatures = decode_array decode_signature value in
              let* active_signature =
                decode_optional decode_index fields "activeSignature"
              in
              let* active_parameter =
                decode_optional decode_index fields "activeParameter"
              in
              Ok (Some { signatures; active_signature; active_parameter; wire })
          | None -> Error "Expected signatures in signature-help response")
      | _ -> Error "Expected a signature-help response or null")

let index_of text needle =
  let length = Utf16.length needle in
  let last = Utf16.length text - length in
  let rec matches from index =
    index = length
    || Utf16.get text (from + index) = Utf16.get needle index
       && matches from (index + 1)
  in
  let rec find from =
    if from > last then None
    else if matches from 0 then Some from
    else find (from + 1)
  in
  find 0

let active_parameter data active =
  match data.signatures.(active).active_parameter with
  | Some _ as index -> index
  | None -> data.active_parameter

let parameter_range data active =
  let signature = data.signatures.(active) in
  match active_parameter data active with
  | Some index when index < Array.length signature.parameters -> (
      match signature.parameters.(index) with
      | Offsets (from, to_) ->
          let length = Utf16.length signature.label in
          Some (min length from, min length to_)
      | Literal text ->
          Option.map
            (fun from -> (from, from + Utf16.length text))
            (index_of signature.label text))
  | _ -> None

type shown = {
  plugin : Plugin.t;
  data : data;
  active : int;
  pos : int;
  classes : string list;
  html : string;
}

let tooltip plugin data active pos =
  let { label; documentation; _ } = data.signatures.(active) in
  let count = Array.length data.signatures in
  let classes, counter =
    if count = 1 then ([ "cm-lsp-signature-tooltip" ], "")
    else
      ( [ "cm-lsp-signature-tooltip"; "cm-lsp-signature-multiple" ],
        Printf.sprintf "<div class=\"cm-lsp-signature-num\">%d/%d</div>"
          (active + 1) count )
  in
  let escape value = Text.escape_html (Text.encode value) in
  let label_html =
    match parameter_range data active with
    | Some (from, to_) when to_ > 0 ->
        let prefix = Utf16.sub label 0 from in
        let active = Utf16.sub label from (to_ - from) in
        let suffix = Utf16.sub label to_ (Utf16.length label - to_) in
        escape prefix ^ "<span class=\"cm-lsp-active-parameter\">"
        ^ escape active ^ "</span>" ^ escape suffix
    | _ -> escape label
  in
  let docs =
    match documentation with
    | None | Some (Text.String "") -> ""
    | Some markup ->
        "<div class=\"cm-lsp-signature-documentation cm-lsp-documentation\">"
        ^ Plugin.doc_to_html plugin markup
        ^ "</div>"
  in
  let html =
    counter ^ "<div class=\"cm-lsp-signature\">" ^ label_html ^ "</div>" ^ docs
  in
  { plugin; data; active; pos; classes; html }

type pending = {
  owner : Plugin.t;
  mutable anchor : int;
  mutable cancel : unit -> unit;
}

type runtime = {
  mutable shown : shown option;
  mutable pending : pending option;
  mutable cancel_delay : unit -> unit;
}

let noop () = ()

let clear_pending runtime =
  let pending = runtime.pending in
  runtime.pending <- None;
  Option.iter (fun pending -> pending.cancel ()) pending

let clear_delay runtime =
  let cancel = runtime.cancel_delay in
  runtime.cancel_delay <- noop;
  cancel ()

let hide runtime =
  let shown = runtime.shown in
  runtime.shown <- None;
  Option.iter (fun shown -> Plugin.hide_tooltip shown.plugin Signature) shown

let show runtime shown =
  runtime.shown <- Some shown;
  Plugin.show_tooltip shown.plugin ~kind:Signature ~from:shown.pos ~to_:None
    ~above:true ~classes:shown.classes ~html:shown.html

let destroy runtime =
  clear_delay runtime;
  clear_pending runtime;
  hide runtime

let same_signatures a b =
  Array.length a.signatures = Array.length b.signatures
  && Array.for_all2
       (fun a b -> Utf16.equal a.label b.label)
       a.signatures b.signatures

let display_result runtime plugin trigger pos = function
  | Some data when Array.length data.signatures > 0 -> (
      let default_active =
        match data.active_signature with
        | Some active when active < Array.length data.signatures -> active
        | _ -> 0
      in
      match runtime.shown with
      | Some shown when same_signatures shown.data data ->
          let active =
            match trigger with
            | Content_change -> shown.active
            | _ -> default_active
          in
          if active_parameter shown.data active <> active_parameter data active
          then show runtime (tooltip plugin data active shown.pos)
      | _ -> show runtime (tooltip plugin data default_active pos))
  | _ -> hide runtime

let start_request runtime plugin trigger previous =
  clear_delay runtime;
  clear_pending runtime;
  if Plugin.has_capability plugin "signatureHelpProvider" = Some false then
    hide runtime
  else
    let view = Plugin.view plugin in
    let pos =
      State.Editor_state.selection (View.Editor_view.state view)
      |> State.Editor_selection.main |> State.Selection_range.head
    in
    match Plugin.to_position plugin pos with
    | None -> ()
    | Some position ->
        let client = Plugin.client plugin in
        let pending = { owner = plugin; anchor = pos; cancel = noop } in
        let is_current () =
          match runtime.pending with
          | Some active -> active == pending
          | None -> false
        in
        runtime.pending <- Some pending;
        Client.sync client;
        if is_current () && Plugin.alive plugin then
          let token =
            Client.request client request
              (Plugin.uri plugin, position, trigger, previous)
              (fun result ->
                if is_current () then (
                  runtime.pending <- None;
                  if Plugin.alive plugin then
                    match result with
                    | Ok data ->
                        display_result runtime plugin trigger pending.anchor
                          data
                    | Error error when trigger = Invoked ->
                        Plugin.report_error plugin "Signature request failed"
                          error
                    | Error _ -> ()))
          in
          if is_current () then
            pending.cancel <- (fun () -> Client.cancel_request client token)
          else Client.cancel_request client token

let trigger_chars plugin ~is_retrigger =
  let chars fields key =
    match List.assoc_opt key fields with
    | Some (Array values) ->
        List.filter_map
          (function
            | String value when value <> "" ->
                Result.to_option
                  (Result.map (fun text -> (value, text)) (Text.decode value))
            | _ -> None)
          values
    | _ -> []
  in
  match Client.server_capabilities (Plugin.client plugin) with
  | Some capabilities -> (
      match
        List.assoc_opt "signatureHelpProvider"
          (Protocol.capability_fields capabilities)
      with
      | Some (Object fields) ->
          let triggers = chars fields "triggerCharacters" in
          if is_retrigger then triggers @ chars fields "retriggerCharacters"
          else triggers
      | _ -> [])
  | None -> []

let typed_trigger plugin update ~is_retrigger =
  if
    View.View_update.doc_changed update
    && List.exists
         (fun tr -> State.Transaction.is_user_event tr "input.type")
         (View.View_update.transactions update)
  then (
    match trigger_chars plugin ~is_retrigger with
    | [] -> None
    | triggers ->
        let found = ref None in
        Change.iter_changes (View.View_update.changes update)
          (fun _ _ _ _ inserted ->
            let text = State.Text.to_string inserted in
            List.iter
              (fun (value, needle) ->
                if Option.is_some (index_of text needle) then
                  found := Some value)
              triggers);
        !found)
  else None

let update runtime update =
  let selection_set = View.View_update.selection_set update in
  let doc_changed = View.View_update.doc_changed update in
  let map = Change.map_pos (View.View_update.changes update) in
  if selection_set then clear_pending runtime
  else if doc_changed then
    Option.iter
      (fun pending -> pending.anchor <- map pending.anchor)
      runtime.pending;
  match Plugin.get (View.View_update.view update) with
  | None -> destroy runtime
  | Some plugin -> (
      (match runtime.pending with
      | Some pending when pending.owner != plugin -> clear_pending runtime
      | _ -> ());
      (match runtime.shown with
      | Some shown when shown.plugin != plugin -> destroy runtime
      | Some shown when doc_changed ->
          let pos = map shown.pos in
          if pos <> shown.pos then show runtime { shown with pos }
      | _ -> ());
      let previous = Option.map (fun shown -> shown.data) runtime.shown in
      match
        typed_trigger plugin update ~is_retrigger:(Option.is_some previous)
      with
      | Some character ->
          start_request runtime plugin (Typed character) previous
      | None when selection_set && Option.is_some previous ->
          clear_delay runtime;
          runtime.cancel_delay <-
            Plugin.after plugin ~ms:250 (fun () ->
                runtime.cancel_delay <- noop;
                if Plugin.alive plugin then
                  start_request runtime plugin Content_change previous)
      | None -> ())

let plugin =
  let spec = { View.View_plugin.default_spec with update; destroy } in
  View.Editor_view.Plugin.define ~spec (fun _ () ->
      { shown = None; pending = None; cancel_delay = noop })

let extension = View.Editor_view.Plugin.extension plugin

let show_signature_help view =
  let find () = View.Editor_view.plugin view plugin in
  let runtime =
    match find () with
    | Some _ as runtime -> runtime
    | None -> (
        let append =
          State.State_effect.of_ State.State_effect.append_config extension
        in
        match
          View.Editor_view.dispatch_specs view
            [ State.Transaction.spec ~effects:[ append ] () ]
        with
        | Ok () -> find ()
        | Error _ -> None)
  in
  match (runtime, Plugin.get view) with
  | Some runtime, Some plugin ->
      let previous = Option.map (fun shown -> shown.data) runtime.shown in
      start_request runtime plugin Invoked previous;
      true
  | _ -> false

let change_signature by view =
  let active =
    Option.bind (View.Editor_view.plugin view plugin) (fun runtime ->
        Option.map (fun shown -> (runtime, shown)) runtime.shown)
  in
  match active with
  | None -> false
  | Some (runtime, shown) ->
      let next = shown.active + by in
      if next >= 0 && next < Array.length shown.data.signatures then
        show runtime (tooltip shown.plugin shown.data next shown.pos);
      true

let next_signature = change_signature 1
let prev_signature = change_signature (-1)

let signature_keymap =
  [
    ("Mod-Shift-Space", show_signature_help);
    ("Mod-Shift-ArrowUp", prev_signature);
    ("Mod-Shift-ArrowDown", next_signature);
  ]

let signature_help ?(keymap = true) () =
  if keymap then
    State.Extension.group
      [ extension; State.Precedence.high (Plugin.keymap signature_keymap) ]
  else extension
