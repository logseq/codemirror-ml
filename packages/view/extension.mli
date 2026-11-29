(** Typed identities for CodeMirror View's plugin definitions. *)

module View_plugin : Codemirror_ml_typed_key.S
(** [create ()] defines an identity indexed by the plugin's value type. An
    editor can [pack] its instance value with that identity, then [project] the
    value when it is queried using the same definition. *)
