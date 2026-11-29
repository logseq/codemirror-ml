(** Server-published lint diagnostics over real editor transactions. *)

val client_extension : Client.extension
(** Include this in the client config before connecting to advertise version
    support. *)

val server_diagnostics : Plugin.connection -> unit -> unit
(** Route diagnostics to editors with [extension]. Returns an unsubscribe
    function. Attach once per connection. *)

val extension : Codemirror_ml_state.Extension.t
(** Diagnostic state, inline decorations, and the 500 ms document sync timer. *)

val get :
  Codemirror_ml_state.Editor_state.t ->
  (Plugin.editor, unit) Codemirror_ml_lint.Lint.t

val point_severity :
  Codemirror_ml_view.Decoration.Widget.t ->
  Codemirror_ml_lint.Lint.severity option
(** Resolve zero-width diagnostics for a host widget renderer. *)
