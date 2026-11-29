(* Port of @codemirror/lsp-client 6.3.1, src/hover.ts.
   Copyright (C) 2025 by Marijn Haverbeke and others. MIT license. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
open Json_rpc

type pointer = Document of int | Tooltip | Outside

let pointer_event_name = "lsp.hover.pointer"
let pointer_event = View.View_event.define pointer_event_name

type marked_string = Markdown of string | Code of string * string
type contents = Marked of marked_string list | Markup of Text.markup
type response = { range : Protocol.range option; contents : contents }

let decode_marked : json -> (marked_string, string) result = function
  | String text -> Ok (Markdown text)
  | Object fields -> (
      match
        (List.assoc_opt "language" fields, List.assoc_opt "value" fields)
      with
      | Some (String language), Some (String code) -> Ok (Code (language, code))
      | _ -> Error "Expected a language and value in hover marked string")
  | _ -> Error "Expected a hover marked string"

let ( let* ) = Result.bind

let decode_contents = function
  | Array values ->
      let rec decode acc = function
        | [] -> Ok (Marked (List.rev acc))
        | item :: rest ->
            let* marked = decode_marked item in
            decode (marked :: acc) rest
      in
      decode [] values
  | Object fields as markup when not (List.mem_assoc "language" fields) ->
      Result.map (fun value -> Markup value) (Text.decode_markup markup)
  | marked -> Result.map (fun value -> Marked [ value ]) (decode_marked marked)

let request =
  Protocol.request "textDocument/hover"
    ~encode:(fun (uri, position) ->
      Some
        (Object
           [
             ("position", Protocol.encode_position position);
             ("textDocument", Protocol.text_document uri);
           ]))
    ~decode:(function
      | Null -> Ok None
      | Object fields -> (
          let* range =
            match List.assoc_opt "range" fields with
            | None | Some Null -> Ok None
            | Some value -> Result.map Option.some (Protocol.decode_range value)
          in
          match List.assoc_opt "contents" fields with
          | None -> Error "Expected contents in hover response"
          | Some value ->
              let* contents = decode_contents value in
              Ok (Some { range; contents }))
      | _ -> Error "Expected a hover response or null")

let render plugin = function
  | Markup markup -> Plugin.doc_to_html plugin markup
  | Marked marked ->
      let render_marked = function
        | Markdown text ->
            Plugin.doc_to_html ~default_kind:Markdown plugin (Text.String text)
        | Code (language, code) -> (
            match
              Plugin.highlight plugin ~fallback_empty:true ~language code
            with
            | Some html -> html
            | None -> Text.escape_html code)
      in
      String.concat "<br>" (List.map render_marked marked)

type pending = { plugin : Plugin.t; pos : int; mutable cancel : unit -> unit }

type status =
  | Idle
  | Waiting of Plugin.t * (unit -> unit)
  | Pending of pending
  | Open of Plugin.t * int * int

type runtime = {
  hover_time_ms : int;
  mutable pointer : int option;
  mutable status : status;
}

let clear runtime =
  let previous = runtime.status in
  runtime.status <- Idle;
  match previous with
  | Idle -> ()
  | Waiting (_, cancel) -> cancel ()
  | Pending pending -> pending.cancel ()
  | Open (plugin, _, _) -> Plugin.hide_tooltip plugin Hover

let bounds plugin pos = function
  | None -> Some (pos, pos)
  | Some ({ start; end_ } : Protocol.range) -> (
      match
        (Plugin.from_position plugin start, Plugin.from_position plugin end_)
      with
      | Some from, Some to_ when from >= 0 && to_ >= from -> Some (from, to_)
      | _ -> None)

let start runtime plugin pos =
  match Plugin.to_position plugin pos with
  | Some position
    when Plugin.has_capability plugin "hoverProvider" <> Some false ->
      let client = Plugin.client plugin in
      let pending = { plugin; pos; cancel = (fun () -> ()) } in
      let current () =
        match runtime.status with
        | Pending active -> active == pending
        | _ -> false
      in
      runtime.status <- Pending pending;
      Client.sync client;
      if current () && Plugin.alive plugin then
        let token =
          Client.request client request
            (Plugin.uri plugin, position)
            (fun result ->
              if current () then (
                runtime.status <- Idle;
                if Plugin.alive plugin then
                  match result with
                  | Ok (Some response) ->
                      Option.iter
                        (fun (from, to_) ->
                          let html = render plugin response.contents in
                          runtime.status <- Open (plugin, from, to_);
                          Plugin.show_tooltip plugin ~kind:Hover ~from
                            ~to_:(Some to_) ~above:true
                            ~classes:
                              [ "cm-lsp-hover-tooltip"; "cm-lsp-documentation" ]
                            ~html)
                        (bounds plugin pos response.range)
                  | Ok None | Error _ -> ()))
        in
        if current () then
          pending.cancel <- (fun () -> Client.cancel_request client token)
        else Client.cancel_request client token
  | _ -> ()

let schedule runtime view ms =
  match (runtime.pointer, Plugin.get view) with
  | Some _, Some plugin ->
      let cancel =
        Plugin.after plugin ~ms (fun () ->
            runtime.status <- Idle;
            if Plugin.alive plugin then
              Option.iter (start runtime plugin) runtime.pointer)
      in
      runtime.status <- Waiting (plugin, cancel)
  | _ -> ()

let pointer runtime view event =
  match View.View_event.get pointer_event event with
  | None -> ()
  | Some Tooltip -> (
      runtime.pointer <- None;
      match runtime.status with Open _ -> () | _ -> clear runtime)
  | Some Outside ->
      runtime.pointer <- None;
      clear runtime
  | Some (Document pos) -> (
      runtime.pointer <- Some pos;
      match runtime.status with
      | Open (_, from, to_) when pos >= from && pos <= to_ -> ()
      | Pending pending when pos = pending.pos -> ()
      | _ ->
          clear runtime;
          schedule runtime view runtime.hover_time_ms)

let update runtime update =
  let doc_changed = View.View_update.doc_changed update in
  if doc_changed then
    runtime.pointer <-
      Option.map
        (State.Change_set.map_pos (View.View_update.changes update))
        runtime.pointer;
  match runtime.status with
  | Pending pending when Plugin.alive pending.plugin ->
      (* The upstream hover driver rechecks the pointer after a view update
         while a response is outstanding. *)
      clear runtime;
      schedule runtime (View.View_update.view update) 20
  | Pending _ -> clear runtime
  | Open (plugin, _, _) when doc_changed || not (Plugin.alive plugin) ->
      clear runtime
  | Waiting (plugin, _) when not (Plugin.alive plugin) -> clear runtime
  | _ -> ()

let plugin =
  let spec =
    {
      View.View_plugin.default_spec with
      update;
      destroy = clear;
      event_observers = [ (pointer_event_name, pointer) ];
    }
  in
  View.Editor_view.Plugin.define ~spec (fun _ hover_time_ms ->
      { hover_time_ms; pointer = None; status = Idle })

let hover_tooltips ?(hover_time_ms = 300) () =
  let hover_time_ms = if hover_time_ms = 0 then 300 else max 0 hover_time_ms in
  View.Editor_view.Plugin.of_ plugin hover_time_ms
