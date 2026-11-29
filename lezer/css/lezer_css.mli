(** The pinned Lezer CSS grammar, with highlighting and external tokenizers. The
    default top rule is [StyleSheet]. Configure [Styles] to parse inline
    declaration lists, such as an HTML style attribute. *)

val parser : unit Lezer_lr.Parse.t
