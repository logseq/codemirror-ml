(** ECMAScript regular expressions over lossless UTF-16 code units. *)

module Utf16 : sig
  type t

  (** Copies its argument. Raises [Invalid_argument] on a value outside
      [0..0xffff]. Valid surrogate pairs and isolated surrogates are preserved. *)
  val of_code_units : int array -> t

  (** Build in index order without retaining the initializer. Every value
      must be in [0..0xffff]. *)
  val init : int -> (int -> int) -> t

  (** Returns a fresh copy. *)
  val to_code_units : t -> int array

  val length : t -> int
  val equal : t -> t -> bool

  (** Returns a constant-time view of the code units in [[start, stop)].
      The backend prepares only the view when it is first matched. *)
  val sub : t -> start:int -> stop:int -> t
end

type t
type match_
type span = { start : int; stop : int }

type compile_error =
  | Invalid_flag of char
  | Duplicate_flag of char
  | Conflicting_unicode_flags
  | Invalid_pattern of string

(** An engine or resource failure while using a compiled expression. *)
exception Execution_error of string

(** Accepts ECMAScript flags [dgimsuvy]. Syntax diagnostic text is supplied by
    the selected engine. Match ranges are always available through this typed
    API, including when the caller omits the JavaScript [d] flag. *)
val compile : ?flags:string -> Utf16.t -> (t, compile_error) result

(** The compiled expression is reusable. [exec] takes and returns the numeric
    JavaScript [lastIndex] explicitly. A match by a global or sticky expression
    sets it to the match end, and failure resets it to zero. Other expressions
    start at zero and preserve [last_index]. A zero-width match leaves the
    cursor at the end of that match. In full Unicode mode, an index inside a
    surrogate pair can match from the start of that pair. *)
val exec : ?last_index:int -> t -> Utf16.t -> match_ option * int

val exec_suffix : ?last_index:int -> t -> Utf16.t -> start:int -> match_ option * int
(** Execute against the suffix beginning at [start]. Anchors, captures and
    [last_index] are relative to the suffix. Repeated calls share the prepared
    input, without converting every suffix from UTF-16 code units. *)

(** All ranges are half-open and measured in UTF-16 code units. *)
val span : match_ -> span

(** The number of capturing groups, excluding the entire match. *)
val capture_count : match_ -> int

(** Index zero refers to the entire match. Returns [None] for an out-of-range
    index or a group that did not participate in this match. *)
val capture : match_ -> int -> span option

(** [None] means the expression has no named groups. Otherwise returns groups
    in their source order, including groups that did not participate. *)
val named_captures : match_ -> (Utf16.t * span option) list option

(** Advances one code unit, or one code point in full Unicode ([u] or [v])
    mode. At the end of the input this returns [length + 1]. Offsets outside
    [0..length] raise [Invalid_argument]. *)
val advance_index : t -> Utf16.t -> int -> int

(** Enumerates non-overlapping matches from [from], defaulting to zero.
    Honors sticky matching and iterates independently of the global flag.
    Advances by [advance_index] after each zero-width match. *)
val find_all : ?from:int -> t -> Utf16.t -> match_ Seq.t

(** JavaScript string replacement with a fresh expression, including numbered
    and named capture substitutions, prefix/suffix substitutions, and global
    zero-width advancement. *)
val replace : t -> Utf16.t -> Utf16.t -> Utf16.t
