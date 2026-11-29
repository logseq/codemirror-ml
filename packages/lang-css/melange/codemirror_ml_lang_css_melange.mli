(** Browser CSSOM support for CSS, Sass, and Less completion. *)

val cssom : Codemirror_ml_state.Extension.t
(** Install this extension once in a Melange editor to enable property-name
    completion using the browser's list of supported CSS properties. *)
