(** Shared input lifecycle rules from [@codemirror/view/src/input.ts]. All
    document coordinates are zero-based UTF-16 code-unit offsets. *)

type bounds = { from_ : int; to_ : int }
type t

val initial : t
val started : t -> bool
val composing : t -> bool

type flush_timing = Microtask | Next_frame

type directive =
  | Delete_selection of bounds list
  | Flush_changes of flush_timing
  | Refresh_composition_view of { delay_ms : int }

type event =
  | Begin_or_update of {
      read_only : bool;
      selection : Codemirror_ml_state.Editor_selection.t;
      main_spans_line_blocks : bool;
    }
  | End_observed of {
      now_ms : float;
      pending_changes : bool;
      android_chrome : bool;
    }
  | End_direct
  | Abandon
  | Record_change

val reduce : t -> event -> t * directive list
(** [Record_change] records a normalized edit reaching default/input-handler
    dispatch, before any handler takes ownership. Clock readings share an epoch.
    Dispatch [Delete_selection] as an [input] user event. Coalesce [Next_frame]
    flushes. Execute delayed refresh only while idle and the host still shows
    composition. *)

val begin_or_update :
  t ->
  state:Codemirror_ml_state.Editor_state.t ->
  main_spans_line_blocks:bool ->
  t * directive list
(** Read the current State selection and read-only facet. The host supplies
    whether the main selection spans rendered line blocks. *)

val directive_transaction :
  Codemirror_ml_state.Editor_state.t ->
  directive ->
  Codemirror_ml_state.Transaction.t option
(** Apply a composition-start deletion against the same State snapshot that
    produced the directive. Timing and view refresh directives belong to the
    host. *)

type key_route = Dispatch | Ignore_for_composition

val route_key :
  t -> now_ms:float -> safari_desktop:bool -> synthetic:bool -> t * key_route
(** For keyboard events. Desktop Safari swallows one real event within 100 ms of
    observed composition end. The adapter supplies its platform facts. *)

type origin = Type | Compose_start | Compose

val user_event : origin -> string

val classify_default_insert : t -> now_ms:float -> t * origin
(** Call once when evaluating the default transaction. A custom input handler
    may take ownership without evaluating it. *)

val has_pending_change : t -> bool
(** True while a late observed edit may still fan out to secondary cursors. *)
