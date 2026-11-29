val find_cluster_break : Utf16.t -> ?forward:bool -> ?include_extending:bool -> int -> int
(** Returns a grapheme break strictly in the chosen direction, or the text
    boundary when no further break is available. Forward and extending are on
    by default. *)
