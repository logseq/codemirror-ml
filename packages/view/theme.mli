(** Semantic targets for the editor theme rules in this slice. Rule and
    declaration order is significant. *)

type target =
  | Editor
  | Content
  | Cursor
  | Drop_cursor
  | Focused_scroller_selection_background
      (** Selection background in the selection layer that is a direct child of
          the focused editor's direct scroller. *)
  | Selection_background
  | Content_native_selection
      (** Host text selection pseudo-element beneath the content area. *)
  | Panels
  | Top_panels
  | Bottom_panels
  | Search_match
  | Selected_search_match
  | Active_line
  | Selection_match
  | Focused_matching_bracket
  | Focused_nonmatching_bracket
  | Gutters
  | Active_line_gutter
  | Fold_placeholder
  | Tooltip
  | Tooltip_arrow_before
      (** Leading pseudo-element of an arrow beneath a tooltip. *)
  | Tooltip_arrow_after
      (** Trailing pseudo-element of an arrow beneath a tooltip. *)
  | Autocomplete_selected_option
      (** An aria-selected list item in the autocomplete tooltip's direct list.
      *)

type rule = {
  targets : target list;
  declarations : Style_mod.Style_spec.t;
}

type kind = Light | Dark
type t = { kind : kind; rules : rule list }

val effective_kind : t list -> kind
(** Like the upstream dark-theme facet, any dark editor theme makes the
    effective theme dark. *)

type compile_error =
  | Style_error of Style_mod.error
  | Unsupported_scope of string

val base_class : string
val light_class : string
val dark_class : string

val compile_theme :
  class_name:string -> Style_mod.spec -> (Style_mod.t, compile_error) result
(** Prefix descendant selectors with [class_name]. A bare [&] selects the editor
    wrapper. *)

val compile_base_theme : Style_mod.spec -> (Style_mod.t, compile_error) result
(** Scope selectors to the editor. [&light] and [&dark] select the editor
    wrapper only in the corresponding mode. *)
