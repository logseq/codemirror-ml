(** A mutable, line-local stream for CodeMirror-style tokenizers.
    All indices count UTF-16 code units. *)

module Text = Codemirror_unicode.Utf16

val is_whitespace_code_unit : int -> bool
(** Test a UTF-16 code unit against ECMAScript whitespace and line terminators. *)

type t

val create : ?override_indent:int -> tab_size:int -> indent_unit:int -> Text.t -> t
(** [tab_size] must be positive. *)

val string : t -> Text.t
val set_string : t -> Text.t -> unit
(** Replace the upstream public line field and invalidate cached indentation.
    The cursor and token-column cache retain their current values. *)

type 'a cache_key

val cache_key : unit -> 'a cache_key

val memoize_line : 'a cache_key -> (Text.t -> 'a) -> t -> 'a
(** Cache one line-local representation in the stream. Replacing the line or
    using a different key invalidates the previous entry. *)

val indent_unit : t -> int
val set_indent_unit : t -> int -> unit
val pos : t -> int
val set_pos : t -> int -> unit
val start : t -> int
val set_start : t -> int -> unit
val eol : t -> bool
val sol : t -> bool
val peek : t -> Text.t option
val next : t -> Text.t option

type matcher =
  | String of Text.t
  | Predicate of (Text.t -> bool)
  | Regexp_test of (Text.t -> bool)

(** A regexp test may retain engine state across calls, such as [lastIndex]. *)
val eat : t -> matcher -> Text.t option
val eat_while : t -> matcher -> bool
val eat_space : t -> bool
val skip_to_end : t -> unit
val skip_to : t -> Text.t -> bool
(** Search in linear time using scratch space proportional to the pattern.
    Searches for a single code unit use constant scratch space. *)

val back_up : t -> int -> unit

val column : t -> int
(** Column at the token start. The column cache advances with token starts. *)

val indentation : t -> int

val match_string :
  ?consume:bool -> ?lowercase:(Text.t -> Text.t) -> t -> Text.t -> bool
(** [lowercase], when provided, transforms both the candidate and the pattern.
    For upstream case-insensitive matching, supply ECMAScript default Unicode
    lowercase conversion. Consumption uses the original pattern length. *)

type 'a regexp_match = { index : int option; first : Text.t; result : 'a }
(** A host regexp result. [index] is relative to the input suffix. Global JS
    matches have no [index]. [first] is element zero of the result. *)

val match_regexp :
  ?consume:bool -> t -> (Text.t -> 'a regexp_match option) -> 'a option
(** The matcher receives the suffix from the stream position, as with
    ECMAScript [slice(pos).match(pattern)]. The returned payload can preserve
    all engine-specific information, including captures and input. *)

val current : t -> Text.t
