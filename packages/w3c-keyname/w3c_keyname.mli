(** Portable keyboard names from [w3c-keyname] 2.2.8.

    Use UTF-8 strings on native/bytecode and JavaScript strings on Melange.
    Native strings may encode isolated surrogate code units using their
    three-byte WTF-8 representation. *)

(** The two strings read from a host's navigator. *)
type navigator = { platform : string; user_agent : string }

(** The upstream compatibility flags. Both may be set at once. *)
type browser = { mac : bool; ie : bool }

val detect_browser : navigator option -> browser
(** Derives the compatibility flags from navigator data. Pass [None] when
    there is no browser navigator. *)

(** The keyboard event fields read by upstream. A missing legacy key code and
    a missing key are represented by [None]. [Some ""] also behaves as a
    missing key. *)
type keyboard_event = {
  key : string option;
  key_code : int option;
  shift_key : bool;
  meta_key : bool;
  ctrl_key : bool;
  alt_key : bool;
}

val base : int -> string option
(** Looks up an unshifted legacy key code using the upstream US-layout table. *)

val shift : int -> string option
(** Looks up a shifted legacy key code. Keys without a shifted variant retain
    their base name. *)

val key_name : browser:browser -> keyboard_event -> string
(** Returns the W3C key name, falling back to the legacy table when required
    by the compatibility flags or event data. *)
