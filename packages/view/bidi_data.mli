type char_type = L | R | AL | EN | AN | ET | CS | NI | NSM

val classify : int -> char_type
val may_be_bidi : int -> bool
