(** EditorView adapter for the LSP client and its workspace. *)

type editor = Codemirror_ml_view.Editor_view.t

type client =
  (Codemirror_ml_state.Text.t, Codemirror_ml_state.Change_set.t) Client.t

type mapping =
  (Codemirror_ml_state.Text.t, Codemirror_ml_state.Change_set.t) Client.mapping

type message = {
  label : string;
  severity : Protocol.message_severity;
  top : bool;
}

val message_class : message -> string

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
    (uri:string ->
    (Codemirror_ml_state.Text.t Workspace.file option -> unit) ->
    unit)
    option;
  update_file :
    (uri:string -> Codemirror_ml_state.Transaction.spec -> unit) option;
  render_markdown : Text.markdown option;
  highlight_language : string -> Codemirror_ml_language.Language.t option;
  highlight_style :
    editor ->
    Codemirror_ml_lezer_highlight.Highlight.Tag.t list ->
    string option;
  sanitize_html : string -> string;
}
(** Host callbacks run on the editor event loop. File callbacks may resolve
    synchronously or asynchronously. Renderers accepting raw Markdown HTML
    should provide a sanitizer before inserting the result into a host surface.
*)

val inert_host : host

type connection
type t

val create :
  ?config:Client.config ->
  ?host:host ->
  ?editor_extensions:Codemirror_ml_state.Extension.t ->
  scheduler:Client.scheduler ->
  unit ->
  connection

val client : t -> client
val connection : t -> connection
val protocol_client : connection -> client

val extension :
  connection ->
  uri:string ->
  ?language_id:string ->
  unit ->
  Codemirror_ml_state.Extension.t

val get : editor -> t option
val view : t -> editor
val uri : t -> string
val alive : t -> bool

val on_destroy : t -> (unit -> unit) -> unit -> unit
(** Register teardown, returning an unsubscribe function. If the plugin has
    already been destroyed, run teardown immediately. *)

val positions : Codemirror_ml_state.Text.t Pos.document
val to_position : ?doc:Codemirror_ml_state.Text.t -> t -> int -> Pos.t option
val from_position : ?doc:Codemirror_ml_state.Text.t -> t -> Pos.t -> int option
val has_capability : t -> string -> bool option
val report_error : t -> string -> Client.error -> unit
val doc_to_html : ?default_kind:Text.markup_kind -> t -> Text.markup -> string

val highlight :
  ?fallback_empty:bool -> t -> language:string -> string -> string option

val keymap :
  ?prevent_default:(string -> bool) ->
  (string * (editor -> bool)) list ->
  Codemirror_ml_state.Extension.t

val show_tooltip :
  t ->
  kind:tooltip_kind ->
  from:int ->
  to_:int option ->
  above:bool ->
  classes:string list ->
  html:string ->
  unit

val hide_tooltip : t -> tooltip_kind -> unit
val display_file : t -> uri:string -> (editor option -> unit) -> unit

val request_file :
  t ->
  uri:string ->
  (Codemirror_ml_state.Text.t Workspace.file option -> unit) ->
  unit

val update_file :
  t -> uri:string -> Codemirror_ml_state.Transaction.spec -> unit

val observe_notification :
  connection -> method_:string -> Client.notification_handler -> unit -> unit
(** Observe notifications that are not handled by the configured client handlers
    or by the built-in window message handling. *)

val open_view : connection -> uri:string -> editor option
val after : t -> ms:int -> (unit -> unit) -> unit -> unit
