(** Syntax-aware completion sources from the pinned JavaScript language package. *)

module Completion = Codemirror_ml_autocomplete.Completion
module State = Codemirror_ml_state

type ('view, 'node) source = ('view, 'node) Codemirror_ml_autocomplete.Editor.editor_source

val if_completable : ('view, 'node) source -> ('view, 'node) source
(** Suppress completion inside the same syntax nodes as the upstream snippet source. *)

val local_completion_source : ('view, 'node) source
(** Complete definitions in the containing scopes, from innermost to outermost. *)

type path = { path : State.Utf16.t list; name : State.Utf16.t }

val completion_path :
  (State.Editor_state.t, 'view) Completion.context -> path option
(** Resolve an identifier or a chain of directly named properties at the query position. *)

module type Scope = sig
  type t
  (** A value represented by the host, with stable equality and hashing for
      its lifetime. *)

  val equal : t -> t -> bool
  val hash : t -> int
  val own_property_names : t -> State.Utf16.t list
  val prototype : t -> t option
  val read : t -> State.Utf16.t -> t
  val is_function : t -> bool
  val is_truthy : t -> bool
end

module Scope_completion (Scope : Scope) : sig
  val source : Scope.t -> Codemirror_ml_autocomplete.Editor.source
  (** Complete names and properties from a host scope with its prototype
      chain. A property read that raises is skipped during enumeration. A
      direct path read propagates the exception, as in the upstream source. *)
end
