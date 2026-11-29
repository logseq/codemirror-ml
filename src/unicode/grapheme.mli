(** CodeMirror's grapheme algorithm from [@marijn/find-cluster-break] 1.0.4.
    Extender data is pinned to the table shipped by that release. *)

val is_extending_char : int -> bool
(** Tests membership in the upstream extender table, which includes Extend and
    selected SpacingMark characters. *)

val find_cluster_break :
  ?forward:bool -> ?include_extending:bool -> Utf16.t -> int -> int
(** Searches from a UTF-16 offset. The defaults are [forward = true] and
    [include_extending = true]. The corresponding string endpoint is returned
    when there is no further break from an in-bounds offset. Disabling extenders
    still preserves pairs, zero-width joiner sequences and flag grouping.
    Out-of-bounds integer offsets follow the upstream algorithm, with
    [Invalid_argument] if the result overflows. *)
