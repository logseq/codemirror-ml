(** Unicode 17.0 normalization. *)

val nfkd : Utf16.t -> Utf16.t
(** Compatibility decomposition and canonical ordering, matching ECMAScript
    [String.prototype.normalize("NFKD")] with Unicode 17.0 data. Unpaired
    surrogate units pass through unchanged and stop combining-mark reordering
    across their position. *)
