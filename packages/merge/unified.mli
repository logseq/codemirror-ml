(** Single-editor merge view. *)

module State = Codemirror_ml_state
module View = Codemirror_ml_view

type action = Accept | Reject

type control_element =
  | Text of State.Utf16.t
  | Element of {
      tag : string;
      attributes : (string * string) list;
      children : control_element list;
      on_press : (unit -> unit) option;
    }

type control_renderer = action -> (unit -> unit) -> control_element
type merge_controls = Show | Hide | Custom of control_renderer

val control_renderer : State.Editor_state.t -> control_renderer option
(** A custom control receives the action and a host callback that resolves its
    current document position when invoked. *)

val unified_merge_view :
  ?highlight_changes:bool ->
  ?gutter:bool ->
  ?syntax_highlight_deletions:bool ->
  ?allow_inline_diffs:bool ->
  ?syntax_highlight_deletions_max_length:int ->
  ?deleted_chunk_max_lines:int ->
  ?merge_controls:merge_controls ->
  ?diff_config:Diff.config ->
  ?collapse_unchanged:Deco.collapse_config ->
  original:State.Change_set.insert ->
  unit ->
  State.Extension.t
(** Compare the editable document with [original]. Strings split on LF and CRLF.
    Highlighting, gutter markers, and controls are enabled by default. The
    pinned 6.13.0 implementation uses fixed limits of 3000 UTF-16 units and 2000
    lines even when callers pass limit overrides. *)

type deletion_style =
  Codemirror_ml_lezer_highlight.Highlight.Tag.t list -> string option

val deletion_highlighter : (deletion_style, deletion_style option) State.Facet.t
(** Resolve tags from the editor language's parser to the active highlight
    classes. The first registered resolver is used. *)

type original_doc_update = { doc : State.Text.t; changes : State.Change_set.t }

val update_original_doc : original_doc_update State.State_effect.key
val get_original_doc : State.Editor_state.t -> State.Text.t

val original_doc_change_effect :
  State.Editor_state.t -> State.Change_set.t -> State.State_effect.t

val accept_chunk : ?pos:int -> View.Editor_view.t -> bool
(** Update the original with the edited text under the cursor or [pos]. *)

val reject_chunk : ?pos:int -> View.Editor_view.t -> bool
(** Restore the original text under the cursor or [pos]. *)

type segment = { text : State.Utf16.t; classes : string }

type deletion = {
  lines_before : segment list list;
  hidden : (int * (unit -> segment list list)) option;
  lines_after : segment list list;
  controls : bool;
}

val is_deletion : View.Decoration.Widget.t -> bool
(** Identify a block deletion widget without materializing its contents. *)

val deletion :
  view:View.Editor_view.t -> View.Decoration.Widget.t -> deletion option
(** Describe a deletion widget in its live view. Hidden lines are generated only
    when their callback is invoked. *)

val inline_deletion : View.Decoration.Widget.t -> State.Utf16.t option
