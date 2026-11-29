(** Classification of text or a grapheme for word movement and selection. *)

type t = Word | Space | Other

val categorizer : word_chars:Utf16.t -> Utf16.t -> t
(** Empty strings and strings containing only ECMAScript whitespace are [Space].
    Text containing an Alphabetic or Number code point, an underscore, or a
    code unit from [word_chars] is [Word]. Other text is [Other]. *)
