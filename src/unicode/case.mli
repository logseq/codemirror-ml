(** Locale-independent case operations using Unicode 17.0. *)

val to_lowercase : Utf16.t -> Utf16.t
(** ECMAScript [String.prototype.toLowerCase], including unconditional
    expansions and Greek final sigma. Unpaired surrogates pass through and
    terminate a cased context. *)

val to_uppercase : Utf16.t -> Utf16.t
(** ECMAScript [String.prototype.toUpperCase], including unconditional
    expansions. Unpaired surrogates pass through. Returns the input directly
    when all its code points are unchanged. *)

val simple_case_fold : int -> int
(** Unicode Default Simple Case Folding, as used by ECMAScript Unicode-mode
    case-insensitive regular expressions. Returns the input when it has no
    mapping, including surrogate units. *)
