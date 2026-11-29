(** Document-level cursor policy from upstream [regexp.ts]. *)

type exec_match = {
  groups : Search_text.span option array;
  named_groups : (Search_text.t * Search_text.span option) list;
}
(** Ranges are UTF-16 offsets relative to the prepared subject. The zero
    index is the whole match. Unmatched groups have no range. *)

module type Engine = sig
  type compiled
  type subject
  type error

  val compile :
    pattern:Search_text.t -> ignore_case:bool -> (compiled, error) result
  (** Compile with ECMAScript global, multiline, and Unicode flags. *)

  val prepare : Search_text.t -> subject

  val exec : compiled -> subject -> from:int -> exec_match option
  (** Start ECMAScript [exec] with the supplied [lastIndex]. The result must
      include the full-match range on success. *)
end

module Make (Engine : Engine) : sig
  val backend :
    ?line_at:(Search_text.t -> int -> Search_text.span) ->
    unit ->
    Engine.error Search_regexp.backend
  (** By default LF separates lines. For documents using a custom line
      separator or an indexed rope, supply the physical [line_at] operation
      with a half-open content range. The end of a physical line is a
      one-unit structural break unless it is the end of the document. *)
end
