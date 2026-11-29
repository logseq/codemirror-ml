(** The editor and client setup corresponding to upstream's
    [languageServerExtensions]. Individual modules can also be installed
    independently. *)

val language_server_extensions :
  ?completion_host:Completion.host ->
  ?rename_host:Rename.host ->
  ?references_host:References.host ->
  unit ->
  Codemirror_ml_state.Extension.t
(** The editor-side bundle, including diagnostics state and default key
    bindings. Supply prompt and panel hosts to enable the corresponding UI. *)

val create :
  ?config:Client.config ->
  ?host:Plugin.host ->
  ?completion_host:Completion.host ->
  ?rename_host:Rename.host ->
  ?references_host:References.host ->
  scheduler:Client.scheduler ->
  unit ->
  Plugin.connection
(** Configure the bundle and register diagnostics before the caller connects.
    Attach each document with [Plugin.extension]. *)
