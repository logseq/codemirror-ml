(** A Lezer parser input over immutable CodeMirror state text. *)

val create : Codemirror_ml_state.Text.t -> Lezer_common.Input.t
(** Offsets count UTF-16 code units. Chunks end at a logical line boundary, and
    structural line breaks are standalone LF chunks. A chunk position outside
    the document is clamped to the nearest boundary. Reads clip their bounds
    to the document and return empty text for a reversed interval. *)
