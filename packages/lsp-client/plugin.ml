(* Editor integration corresponding to upstream src/plugin.ts and DefaultWorkspace. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view
module Language = Codemirror_ml_language.Language
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Registry = Map.Make (String)
module Cleanup = Map.Make (Int)

type editor = View.Editor_view.t
type client = (State.Text.t, State.Change_set.t) Client.t
type mapping = (State.Text.t, State.Change_set.t) Client.mapping

type message = {
  label : string;
  severity : Protocol.message_severity;
  top : bool;
}

let message_class { severity; _ } =
  let level =
    match severity with
    | Protocol.Error -> "error"
    | Warning -> "warning"
    | Info | Log | Other _ -> "info"
  in
  "cm-lsp-message cm-lsp-message-" ^ level

type tooltip_kind = Hover | Signature

type tooltip = {
  kind : tooltip_kind;
  from : int;
  to_ : int option;
  above : bool;
  classes : string list;
  html : string;
}

type host = {
  mount_theme : editor -> Style_mod.t -> unit;
  show_message : editor -> message -> unit;
  show_tooltip : editor -> tooltip -> unit;
  hide_tooltip : editor -> tooltip_kind -> unit;
  display_file : (uri:string -> (editor option -> unit) -> unit) option;
  request_file :
    (uri:string -> (State.Text.t Workspace.file option -> unit) -> unit) option;
  update_file : (uri:string -> State.Transaction.spec -> unit) option;
  render_markdown : Text.markdown option;
  highlight_language : string -> Language.t option;
  highlight_style : editor -> Highlight.Tag.t list -> string option;
  sanitize_html : string -> string;
}

let inert_host =
  {
    mount_theme = (fun _ _ -> ());
    show_message = (fun _ _ -> ());
    show_tooltip = (fun _ _ -> ());
    hide_tooltip = (fun _ _ -> ());
    display_file = None;
    request_file = None;
    update_file = None;
    render_markdown = None;
    highlight_language = (fun _ -> None);
    highlight_style = (fun _ _ -> None);
    sanitize_html = Fun.id;
  }

type connection = {
  client : client;
  host : host;
  scheduler : Client.scheduler;
  editor_extensions : State.Extension.t;
  views : editor Registry.t ref;
  observers : (string, (unit ref * Client.notification_handler) list) Hashtbl.t;
}

type t = {
  connection : connection;
  view : editor;
  uri : string;
  mutable active : bool;
  mutable cleanup : (unit -> unit) Cleanup.t;
  mutable next_cleanup : int;
}

let positions : State.Text.t Pos.document =
  {
    lines = State.Text.lines;
    line_at =
      (fun doc pos ->
        if pos < 0 || pos > State.Text.length doc then None
        else
          let line = State.Text.line_bounds_at doc pos in
          Some (line.number - 1, line.from));
    line =
      (fun doc index ->
        if index < 0 || index >= State.Text.lines doc then None
        else
          let line = State.Text.line_bounds doc (index + 1) in
          Some (line.from, line.to_ - line.from));
  }

let document_ops : State.Text.t Workspace.document_ops =
  let text doc = Text.encode (State.Text.to_string doc) in
  { positions; length = State.Text.length; text }

let change_ops : (State.Text.t, State.Change_set.t) Workspace.change_ops =
  let module Change = State.Change_set in
  {
    empty = Change.is_empty;
    lengths =
      (fun changes -> (Change.length changes, Change.new_length changes));
    compose = Change.compose;
    iter_changes =
      (fun changes visit ->
        Change.iter_changes changes (fun from to_ _ _ inserted ->
            visit ~from ~to_ ~inserted));
    map_pos =
      (fun changes pos ~assoc mode ->
        let mode : State.Change_desc.map_mode =
          match mode with
          | Workspace.Simple -> Simple
          | Track_del -> Track_del
          | Track_before -> Track_before
          | Track_after -> Track_after
        in
        Change.map_pos_tracked changes ~assoc ~mode pos);
  }

let create ?(config = Client.default_config) ?(host = inert_host)
    ?(editor_extensions = State.Extension.empty) ~scheduler () =
  let workspace = Workspace.create document_ops change_ops in
  let views = ref Registry.empty and observers = Hashtbl.create 4 in
  let on_event event =
    match event with
    | Client.Unhandled_notification notification ->
        let handlers = Hashtbl.find_opt observers notification.method_ in
        if
          not
            (Option.is_some
               (Option.bind handlers
                  (List.find_opt (fun (_, handler) -> handler notification))))
        then config.on_event event
    | Window_message
        { severity = (Error | Warning | Info) as severity; message } ->
        let first_view =
          List.find_map
            (fun (file : _ Workspace.file) -> Registry.find_opt file.uri !views)
            (Workspace.files workspace)
        in
        Option.iter
          (fun view ->
            host.show_message view { label = message; severity; top = true })
          first_view;
        config.on_event event
    | _ -> config.on_event event
  in
  let client =
    Client.create ~config:{ config with on_event } ~scheduler workspace
  in
  { client; host; scheduler; editor_extensions; views; observers }

let connection t = t.connection
let protocol_client connection = connection.client
let client t = t.connection.client
let view t = t.view
let uri t = t.uri
let alive t = t.active && not (View.Editor_view.destroyed t.view)
let open_view connection ~uri = Registry.find_opt uri !(connection.views)

let register view (connection, uri, language_id) =
  connection.host.mount_theme view (Lazy.force Theme.style);
  let state = View.Editor_view.state view in
  let language_id =
    match language_id with
    | Some id when id <> "" -> id
    | _ ->
        Option.fold ~none:"" ~some:Language.name
          (State.Editor_state.facet state Language.language)
  in
  let t =
    {
      connection;
      view;
      uri;
      active = true;
      cleanup = Cleanup.empty;
      next_cleanup = 0;
    }
  in
  if Workspace.get_file (Client.workspace connection.client) uri <> None then
    invalid_arg "LSP workspace already has an open editor for this URI";
  connection.views := Registry.add uri view !(connection.views);
  (match
     Client.open_file connection.client ~uri ~language_id
       (State.Editor_state.doc state)
   with
  | Ok () -> ()
  | Error `Already_open ->
      connection.views := Registry.remove uri !(connection.views);
      invalid_arg "LSP workspace already has an open editor for this URI");
  t

let update t update =
  if View.View_update.doc_changed update then
    let doc = State.Editor_state.doc (View.View_update.state update) in
    let changes = View.View_update.changes update in
    match
      Workspace.record_change
        (Client.workspace (client t))
        ~uri:t.uri ~doc changes
    with
    | Ok () -> ()
    | Error Not_open ->
        invalid_arg "LSP editor no longer owns its workspace file"
    | Error Length_mismatch ->
        invalid_arg "LSP editor transaction has the wrong starting length"

let destroy t =
  t.active <- false;
  t.connection.views := Registry.remove t.uri !(t.connection.views);
  let cleanup = t.cleanup in
  t.cleanup <- Cleanup.empty;
  let failure = ref None in
  let run f =
    match f () with
    | () -> ()
    | exception exn -> if !failure = None then failure := Some exn
  in
  run (fun () -> Client.close_file (client t) ~uri:t.uri);
  Cleanup.iter (fun _ callback -> run callback) cleanup;
  Option.iter raise !failure

let on_destroy t callback =
  if t.active then (
    let id = t.next_cleanup in
    t.next_cleanup <- id + 1;
    t.cleanup <- Cleanup.add id callback t.cleanup;
    fun () -> t.cleanup <- Cleanup.remove id t.cleanup)
  else (
    callback ();
    fun () -> ())

let plugin =
  let spec = { View.View_plugin.default_spec with update; destroy } in
  View.Editor_view.Plugin.define ~spec register

let extension connection ~uri ?language_id () =
  State.Extension.group
    [
      View.Editor_view.Plugin.of_ plugin (connection, uri, language_id);
      connection.editor_extensions;
    ]

let get view = View.Editor_view.plugin view plugin
let document t = State.Editor_state.doc (View.Editor_view.state t.view)

let to_position ?doc t pos =
  Pos.to_position positions (Option.value ~default:(document t) doc) pos

let from_position ?doc t pos =
  Pos.from_position positions (Option.value ~default:(document t) doc) pos

let has_capability t name =
  Option.map
    (fun caps -> Protocol.has_capability caps name)
    (Client.server_capabilities (client t))

let error_message : Client.error -> string = function
  | Not_connected -> "Not connected"
  | Disconnected -> "Disconnected"
  | Timed_out -> "Request timed out"
  | Transport_error message | Invalid_result message -> message
  | Server_error error -> error.message

let report_error t label error =
  if alive t then
    let label =
      State.Editor_state.phrase (View.Editor_view.state t.view) label
    in
    t.connection.host.show_message t.view
      {
        label = label ^ ": " ^ error_message error;
        severity = Error;
        top = true;
      }

let highlight ?(fallback_empty = false) t ~language text =
  let host = t.connection.host in
  let selected =
    match host.highlight_language language with
    | Some _ as selected -> selected
    | None -> (
        let state = View.Editor_view.state t.view in
        match State.Editor_state.facet state Language.language with
        | Some active as selected
          when Language.name active = language
               || (fallback_empty && language = "") ->
            selected
        | _ -> None)
  in
  match (selected, Text.decode text) with
  | Some language, Ok code ->
      let buffer = Buffer.create (String.length text) in
      let parser = Language.parser language in
      let tree =
        Lezer_common.Parser.parse parser (Lezer_common.Input.of_text code)
      in
      let style =
        Highlight.Highlighter.make ~style:(host.highlight_style t.view) ()
      in
      Highlight.highlight_code
        ~put_text:(fun code cls ->
          let escaped = Text.escape_html (Text.encode code) in
          if cls = "" then Buffer.add_string buffer escaped
          else
            let attribute = Buffer.create (String.length cls) in
            String.iter
              (function
                | '"' -> Buffer.add_string attribute "&quot;"
                | '&' -> Buffer.add_string attribute "&amp;"
                | '<' -> Buffer.add_string attribute "&lt;"
                | char -> Buffer.add_char attribute char)
              cls;
            Buffer.add_string buffer "<span class=\"";
            Buffer.add_buffer buffer attribute;
            Buffer.add_string buffer "\">";
            Buffer.add_string buffer escaped;
            Buffer.add_string buffer "</span>")
        ~put_break:(fun () -> Buffer.add_string buffer "<br>")
        code tree [ style ];
      Some (Buffer.contents buffer)
  | _ -> None

let doc_to_html ?(default_kind = Text.Plaintext) t markup =
  let host = t.connection.host in
  host.sanitize_html
    (Text.doc_to_html ?markdown:host.render_markdown ~highlight:(highlight t)
       ~default_kind markup)

let show_tooltip t ~kind ~from ~to_ ~above ~classes ~html =
  if alive t then
    t.connection.host.show_tooltip t.view
      { kind; from; to_; above; classes; html }

let hide_tooltip t kind = t.connection.host.hide_tooltip t.view kind

let display_file t ~uri finish =
  match t.connection.host.display_file with
  | Some show -> show ~uri finish
  | None -> finish (open_view t.connection ~uri)

let request_file t ~uri finish =
  match t.connection.host.request_file with
  | Some request -> request ~uri finish
  | None -> finish (Workspace.get_file (Client.workspace (client t)) uri)

let update_file t ~uri spec =
  match t.connection.host.update_file with
  | Some update -> update ~uri spec
  | None ->
      Option.iter
        (fun view -> ignore (View.Editor_view.dispatch_specs view [ spec ]))
        (open_view t.connection ~uri)

let observe_notification connection ~method_ handler =
  let token = ref () in
  let observers = connection.observers in
  let handlers =
    Option.value ~default:[] (Hashtbl.find_opt observers method_)
  in
  Hashtbl.replace observers method_ (handlers @ [ (token, handler) ]);
  fun () ->
    match Hashtbl.find_opt observers method_ with
    | None -> ()
    | Some handlers -> (
        match List.filter (fun (id, _) -> id != token) handlers with
        | [] -> Hashtbl.remove observers method_
        | remaining -> Hashtbl.replace observers method_ remaining)

let after t ~ms callback = t.connection.scheduler.after ~ms callback

let keymap ?(prevent_default = fun _ -> false) bindings =
  let module Keymap = View.Keymap in
  let commands = Hashtbl.create (List.length bindings) in
  let bindings =
    List.mapi
      (fun i (key, command) ->
        let shortcut =
          match Keymap.parse_shortcut key with
          | Ok shortcut -> shortcut
          | Error _ -> invalid_arg ("Invalid LSP key binding " ^ key)
        in
        let id = string_of_int i in
        Hashtbl.add commands id command;
        Keymap.binding ~key:shortcut ~run:id
          ~prevent_default:(prevent_default key) ())
      bindings
  in
  let compile platform =
    lazy
      (match Keymap.compile ~platform bindings with
      | Ok map -> map
      | Error (Prefix_conflict key) ->
          invalid_arg ("Conflicting LSP key binding " ^ key))
  in
  let mac = compile Keymap.Mac and other = compile Keymap.Other in
  let spec =
    {
      View.View_plugin.default_spec with
      event_handlers =
        [
          ( "keydown",
            fun (editor, context) view event ->
              match View.View_event.get Keymap.keydown event with
              | None -> false
              | Some (platform, key) ->
                  let map =
                    Lazy.force (if platform = Keymap.Mac then mac else other)
                  in
                  let result =
                    Keymap.dispatch map context
                      ~now_ms:(View.Editor_view.now_ms view) ~editor key
                      ~run:(fun id _ ->
                        if (Hashtbl.find commands id) view then Keymap.Handled
                        else Pass)
                  in
                  result.prevent_default );
        ];
    }
  in
  View.Editor_view.Plugin.extension
    (View.Editor_view.Plugin.define ~spec (fun _ () ->
         (Keymap.create_editor_id (), Keymap.create_context ())))
