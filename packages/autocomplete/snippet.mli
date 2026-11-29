(* Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others *)
(* SPDX-License-Identifier: MIT *)

(** Backend-neutral CodeMirror snippet templates and their active-field state. *)

type text = int array
(** UTF-16 code units in [0, 0xffff], including unpaired surrogates. Adapters
    must preserve units verbatim when converting host strings. *)

type position = int
(** A zero-based UTF-16 code-unit offset. *)

type template

val parse : text -> template
(** Compile a template. CRLF, CR and LF each separate lines. *)

type field_range = { field : int; from : position; to_ : position }
(** [field] is the zero-based visit order. Occurrences sharing it have linked
    selections. Ranges are half-open for text, inclusive for hit testing. *)

type instance = { lines : text list; ranges : field_range list }
(** Literal insertion lines in document order and absolute ranges in parser
    occurrence order. Treat adjacent lines as separated by one document unit,
    even if the host serializes them with CRLF. *)

val instantiate :
  template -> at:position -> line_text:text -> indent_unit:text -> instance
(** Supply the leading ECMAScript whitespace of the pre-edit line containing
    [at], or a line slice that includes all of it. That whitespace prefixes
    each subsequent template line. Each leading template tab on those lines
    adds one [indent_unit]. Single-line templates do not read [line_text]. *)

type selection_range = { anchor : position; head : position }

val select_field : field_range list -> int -> selection_range list
(** Build the forward selection for each occurrence, retaining their order.
    Pass these ranges to the host selection constructor with main index zero
    before normalization, then apply the host's multiple-selection policy. *)

type active

val active_field : active -> int

val active_ranges : active -> field_range list
(** All occurrences in parser order. Render empty ranges as point widgets and
    nonempty ranges as marks while the snippet is active. *)

type association = Before | After
type map_mode = Track_del

type map_position =
  position -> assoc:association -> mode:map_mode -> position option
(** Maps between transaction coordinate spaces. [Track_del] returns [None]
    when a replaced interval strictly contains the old position. Association
    determines which side of inserted text an endpoint follows. *)

type state_effect = Set_active of active option

val map_effect : map_position -> state_effect -> state_effect
(** Map a set effect when composing transactions. An occurrence losing either
    endpoint turns the effect into [Set_active None]. *)

type dispatch = {
  selection : selection_range list option;
  snippet_effect : state_effect option;
  scroll_into_view : bool;
}
(** [None] leaves the corresponding selection or snippet effect unspecified. *)

type replacement = { replace_from : position; replace_to : position; insert : text list }

type 'completion application = {
  replacement : replacement;
  dispatch : dispatch;
  picked_completion : 'completion option;
  install_snippet : bool;
}
(** Dispatch the replacement and the selection/effect together. For
    [Some completion], annotate the transaction with the picked completion and
    ["input.complete"]. [install_snippet] requests lazy installation of state,
    decorations, snippet keymap, pointer handling and theme. The host uses the
    first configured keymap or defaults to Tab, Shift-Tab and Escape, at the
    highest keymap precedence. *)

val start :
  template ->
  at:position ->
  to_:position ->
  line_text:text ->
  indent_unit:text ->
  main:selection_range ->
  installed:bool ->
  completion:'completion option ->
  'completion application
(** Prepare an insertion. If [to_] equals the ordered start of [main],
    replacement runs through its ordered end. [installed] describes whether
    the snippet extension has been configured, including when inactive. *)

val has_next_field : active option -> bool
val has_prev_field : active option -> bool
val next_field : active option -> dispatch option
val prev_field : active option -> dispatch option
val clear : active option -> dispatch option

val pointer_select : active option -> position option -> dispatch option
(** The host resolves coordinates to a document position. The first
    occurrence containing the position, including both endpoints, wins.
    Commands return [None] if unhandled. Selecting the last field clears the
    active session while placing the selection. *)

val update :
  active option ->
  effects:state_effect list ->
  changes:map_position option ->
  selection:selection_range list option ->
  active option
(** Reduce a transaction. The first set effect wins and is already in the
    final document coordinates. Otherwise map ranges on document changes,
    then invalidate if any explicitly selected range is outside every
    occurrence of the current field. Supply [None] for omitted selections,
    including when the host only maps its previous selection. *)

(** Editor integration. The annotation key is shared with the completion
    controller so custom snippet callbacks publish the picked candidate. *)

val apply_template :
  ?picked_completion:'completion Codemirror_ml_state.Annotation.key ->
  template ->
  state:Codemirror_ml_state.Editor_state.t ->
  completion:'completion option ->
  from:int ->
  to_:int ->
  Codemirror_ml_state.Transaction.t

val snippet :
  ?picked_completion:
    (Codemirror_ml_view.Editor_view.t, 'node) Completion.t
    Codemirror_ml_state.Annotation.key ->
  text ->
  Codemirror_ml_view.Editor_view.t ->
  (Codemirror_ml_view.Editor_view.t, 'node) Completion.t option ->
  from:int ->
  to_:int ->
  unit
(** Preparse a template and return an application callback. Use [None] as the
    candidate for programmatic insertion. *)

val snippet_completion :
  picked_completion:
    (Codemirror_ml_view.Editor_view.t, 'node) Completion.t
    Codemirror_ml_state.Annotation.key ->
  text ->
  (Codemirror_ml_view.Editor_view.t, 'node) Completion.t ->
  (Codemirror_ml_view.Editor_view.t, 'node) Completion.t

val active_snippet : Codemirror_ml_state.Editor_state.t -> active option
val has_next_snippet_field : Codemirror_ml_state.Editor_state.t -> bool
val has_prev_snippet_field : Codemirror_ml_state.Editor_state.t -> bool
val next_snippet_field : Codemirror_ml_state.Editor_state.command
val prev_snippet_field : Codemirror_ml_state.Editor_state.command
val clear_snippet : Codemirror_ml_state.Editor_state.command

val snippet_keymap :
  ( Codemirror_ml_view.Keymap.state_binding list,
    Codemirror_ml_view.Keymap.state_binding list )
  Codemirror_ml_state.Facet.t
