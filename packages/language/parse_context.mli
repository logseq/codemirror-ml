(** The incremental parser context from CodeMirror's [language.ts]. *)

type t

type readiness = ((unit, exn) result -> unit) -> unit
(** A host readiness source. Report settlement once on the editor's event loop.
    Callbacks may also settle inline for already-resolved work. *)

val create :
  ?clock_ms:(unit -> float) ->
  Lezer_common.Parser.t ->
  Codemirror_ml_state.Editor_state.t ->
  viewport:Lezer_common.Range.t ->
  t
(** The optional clock supports deterministic budgets and host clock injection.
*)

val state : t -> Codemirror_ml_state.Editor_state.t
val tree : t -> Lezer_common.Tree.t
val tree_length : t -> int
val fragments : t -> Lezer_common.Fragment.t list
val viewport : t -> Lezer_common.Range.t

val work : ?upto:int -> t -> stop:(unit -> bool) -> bool
(** Steps the current parse until it finishes through [upto] (the end of the
    document by default) or [stop] returns true between advances. A suspended
    parse can be resumed. *)

val work_for : ?upto:int -> t -> timeout_ms:float -> bool

val take_tree : t -> unit
(** Finish the active partial parse at its current frontier and save the tree
    and open fragments. *)

val changes :
  t ->
  Codemirror_ml_state.Change_desc.t ->
  Codemirror_ml_state.Editor_state.t ->
  t
(** Create a context for the derived editor state, mapping reusable fragments
    and skipped regions through the given document changes. *)

val update_viewport : t -> Lezer_common.Range.t -> bool
(** Update the viewport. If a skipped region became visible, invalidate the
    relevant fragments, reset the active parse and return true. *)

val reset : t -> unit
val skip_until_in_view : t -> Lezer_common.Range.t -> unit

val skipping_parser : ?until:readiness -> unit -> Lezer_common.Parser.t
(** Create a temporary nested parser that returns an empty tree over the
    supplied ranges and prevents those ranges from being reused as parsed. *)

val is_done : t -> int -> bool
(** Test whether completed reusable syntax covers the prefix through this
    position. *)

val current : unit -> t option
(** The current context while invoking a parser, scoped to its editor domain. A
    single context is owned by one editor event loop. *)

val take_readiness : t -> readiness list
(** Drain the pending nested-parser readiness sources for a host worker. *)
