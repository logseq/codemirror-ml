type change = { from_a : int; to_a : int; from_b : int; to_b : int }
(** CodeMirror two-way diff and presentation cleanup. Ranges use half-open
    UTF-16 code-unit positions. *)

val offset : ?offset_b:int -> change -> int -> change
(** Shift a change by the given A offset. The B offset defaults to the A offset.
*)

type config

val config :
  ?scan_limit:int ->
  ?timeout_ms:int ->
  ?now_ms:(unit -> float) ->
  ?override:(Utf16.t -> Utf16.t -> change list) ->
  unit ->
  config
(** [scan_limit] bounds the detailed scan. A nonzero [timeout_ms] requires
    [now_ms], a host clock returning milliseconds. [override] supplies the raw
    changes and must return ordered ranges for the two inputs. *)

type result = { changes : change list; precise : bool }

val diff : ?config:config -> Utf16.t -> Utf16.t -> result
(** Raw diff. Precision is false on the upstream crude-search path or when a
    surrogate-adjacent split would leave the search unable to advance. Each
    custom override starts with precise results. *)

val presentable_diff : ?config:config -> Utf16.t -> Utf16.t -> result
(** Raw diff followed by word, line and short-gap cleanup. Override inputs
    remain immutable. *)
