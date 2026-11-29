(** Completion sources attached to production editor language data. *)

type ('view, 'node) editor_source =
  (Codemirror_ml_state.Editor_state.t, 'view, 'node, Codemirror_ml_state.Change_desc.t)
  Completion.source

type ('view, 'node) host = {
  apply_snippet :
    Snippet.template -> 'view -> ('view, 'node) Completion.t ->
    from:int -> to_:int -> unit;
}
(** The backend applies a snippet using the selected option and UTF-16 range,
    including snippet state, selection and the picked-completion annotation. *)

type source = { run : 'view 'node. ('view, 'node) host -> ('view, 'node) editor_source }
(** One source usable by any view backend. Bind [run] to the active host to query it. *)

val language_data : source Codemirror_ml_state.Editor_state.Language_data.key

val sources_at : Codemirror_ml_state.Editor_state.t -> pos:int -> source list
(** Read the active contributions in precedence order. The source records
    retain their identity across lookups. *)

val complete_from_list : ('view, 'node) Completion.t list -> ('view, 'node) editor_source

val snippet_completion :
  ('view, 'node) host -> Snippet.template -> ('view, 'node) Completion.t ->
  ('view, 'node) Completion.t
(** Use the snippet to apply a completion, retaining its other properties. *)
