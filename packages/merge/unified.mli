(** Unified editor integration for [@codemirror/merge]. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

type control = Accept | Reject

type merge_controls =
  | Show
  | Hide
  | Custom of (control -> Merge_widget.action -> Merge_widget.node)

type original_doc_update = { doc : State.Text.t; changes : State.Change_set.t }

val unified_merge_view :
  ?highlight_changes:bool ->
  ?gutter:bool ->
  ?syntax_highlight_deletions:bool ->
  ?allow_inline_diffs:bool ->
  ?syntax_highlight_deletions_max_length:int ->
  ?deleted_chunk_max_lines:int ->
  ?merge_controls:merge_controls ->
  ?diff_config:Diff.config ->
  ?collapse_unchanged:Merge_deco.collapse_config ->
  original:State.Change_set.insert ->
  unit ->
  State.Extension.t
(** Compare the editable document with [original]. String originals split on LF
    and CRLF. Highlighting, the gutter and merge controls are on by default. As
    in 6.13.0, the effective syntax and line limits are fixed at 3000 and 2000
    even when callers pass different values. *)

type deletion_style =
  Codemirror_ml_lezer_highlight.Highlight.Tag.t list -> string option

val deletion_highlighter : (deletion_style, deletion_style option) State.Facet.t
(** Resolve syntax tags in deleted lines to the active highlight classes in the
    host. The first provider is used with the editor language's parser. *)

val update_original_doc : original_doc_update State.State_effect.key
val get_original_doc : State.Editor_state.t -> State.Text.t

val original_doc_change_effect :
  State.Editor_state.t -> State.Change_set.t -> State.State_effect.t

val accept_chunk : ?pos:int -> View.Editor_view.t -> bool
(** Update the original with the edited text under the cursor or [pos]. *)

val reject_chunk : ?pos:int -> View.Editor_view.t -> bool
(** Restore the original text under the cursor or [pos]. *)
