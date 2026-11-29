(** Platform-independent key binding compilation and key-down dispatch.

    Hosts determine key names, focus scope, and the ordering of keymap facets
    before calling this module. *)

type platform = Mac | Windows | Linux | Other
type modifier = Alt | Ctrl | Meta | Shift | Mod
type modifiers = { alt : bool; ctrl : bool; meta : bool; shift : bool }

val no_modifiers : modifiers

type key

val key_of_name : string -> key
(** Takes a normalized key name encoded as UTF-8, or WTF-8 for an isolated
    surrogate. [Space] is an alias for the literal space key. *)

val key_name : key -> string

type stroke
type shortcut

val stroke : ?modifiers:modifier list -> key -> stroke
val shortcut : stroke -> stroke list -> shortcut

type parse_error = Empty_shortcut | Empty_key | Unknown_modifier of string

val parse_shortcut : string -> (shortcut, parse_error) result
(** Parses CodeMirror binding names such as [Mod-k Ctrl--]. Modifier aliases are
    case-insensitive. [Mod] is resolved when the map is compiled. Omit the
    shortcut to represent an absent binding. An empty stroke is an error. *)

type scope = string

val editor_scope : scope

type command_id = string
type command_outcome = Pass | Handled
type binding

val binding :
  ?key:shortcut ->
  ?mac:shortcut ->
  ?windows:shortcut ->
  ?linux:shortcut ->
  ?run:command_id ->
  ?shift:command_id ->
  ?any:command_id ->
  ?scopes:scope list ->
  ?prevent_default:bool ->
  ?stop_propagation:bool ->
  unit ->
  binding
(** Scopes default to [editor_scope]. A matching platform shortcut overrides
    [key]. A [shift] command adds a binding with Shift on the first stroke.
    [any] registers a catch-all callback at this binding's precedence. The
    cancellation flags apply to the explicit shortcuts. [prevent_default]
    applies even when every command passes. [stop_propagation] applies when the
    shortcut handles the event or [prevent_default] is also set. *)

type t
type compile_error = Prefix_conflict of string

val compile : platform:platform -> binding list -> (t, compile_error) result
(** Bindings are in decreasing precedence. A complete binding cannot also be a
    prefix anywhere in the compiled map, including across scopes. *)

type event = {
  key : key;
  modifiers : modifiers;
  base_key : key option;
  shifted_key : key option;
  is_modifier : bool;
}
(** [key] is the produced key after the host's event-name normalization.
    [base_key] and [shifted_key] are optional layout fallbacks. [is_modifier]
    indicates keys that leave a pending chord intact, including CapsLock. For
    browser parity, use CodeMirror's modifier key-code classification. *)

type editor_id

val create_editor_id : unit -> editor_id
(** Create once per editor view and reuse across keymap reconfigurations. *)

type context

val create_context : unit -> context
(** Share one context among views that should share a single pending chord. *)

type dispatch_result = {
  handled : bool;
  prevent_default : bool;
  stop_propagation : bool;
}
(** [handled] means a callback succeeded or a chord prefix matched. The host
    applies the two event effects independently. Upstream's [runScopeHandlers]
    boolean corresponds to [prevent_default]. *)

val dispatch :
  t ->
  context ->
  now_ms:float ->
  editor:editor_id ->
  ?scope:scope ->
  event ->
  run:(command_id -> event -> command_outcome) ->
  dispatch_result
(** Dispatch a key-down event in a single scope, defaulting to [editor_scope].
    Pass finite timestamps from the same monotonic clock in milliseconds. Chords
    expire after 4,000 ms. Reusing a command ID deduplicates regular callbacks
    within one dispatch. Catch-alls registered after a specific key can run
    again as fallback if their key-specific invocation passed. *)
