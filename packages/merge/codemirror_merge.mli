(** Public entry points for CodeMirror Merge. *)

module Utf16 = Utf16
module Diff = Diff
module Chunk = Chunk
module Merge_state = Merge_state
module Merge_deco = Merge_deco
module Merge_widget = Merge_widget
module Merge_view = Merge_view
module Unified = Unified

val diff : ?config:Diff.config -> Utf16.t -> Utf16.t -> Diff.result
val presentable_diff : ?config:Diff.config -> Utf16.t -> Utf16.t -> Diff.result

val get_chunks :
  Codemirror_ml_state.Editor_state.t ->
  (Chunk.t list * Merge_state.side option) option

val go_to_next_chunk :
  Codemirror_ml_state.Editor_state.t ->
  dispatch:(Codemirror_ml_state.Transaction.t -> unit) ->
  bool

val go_to_previous_chunk :
  Codemirror_ml_state.Editor_state.t ->
  dispatch:(Codemirror_ml_state.Transaction.t -> unit) ->
  bool

val merge_view_siblings :
  Codemirror_ml_view.Editor_view.t ->
  (Codemirror_ml_view.Editor_view.t * Codemirror_ml_view.Editor_view.t) option

val uncollapse_unchanged : int Codemirror_ml_state.State_effect.key

val unified_merge_view :
  ?highlight_changes:bool ->
  ?gutter:bool ->
  ?syntax_highlight_deletions:bool ->
  ?allow_inline_diffs:bool ->
  ?syntax_highlight_deletions_max_length:int ->
  ?deleted_chunk_max_lines:int ->
  ?merge_controls:Unified.merge_controls ->
  ?diff_config:Diff.config ->
  ?collapse_unchanged:Merge_deco.collapse_config ->
  original:Codemirror_ml_state.Change_set.insert ->
  unit ->
  Codemirror_ml_state.Extension.t

val accept_chunk : ?pos:int -> Codemirror_ml_view.Editor_view.t -> bool
val reject_chunk : ?pos:int -> Codemirror_ml_view.Editor_view.t -> bool

val get_original_doc :
  Codemirror_ml_state.Editor_state.t -> Codemirror_ml_state.Text.t

val original_doc_change_effect :
  Codemirror_ml_state.Editor_state.t ->
  Codemirror_ml_state.Change_set.t ->
  Codemirror_ml_state.State_effect.t

val update_original_doc :
  Unified.original_doc_update Codemirror_ml_state.State_effect.key
