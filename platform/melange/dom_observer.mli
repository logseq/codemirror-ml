(** Native MutationObserver transport for the edit subtree, corresponding to
    [domobserver.ts]. *)

type t
type batch
type mutation

type change =
  | Child_list of {
      added : Dom.node_list;
      removed : Dom.node_list;
      previous : Dom.node option;
      next : Dom.node option;
    }
  | Character_data of { old_value : Utf16.t option }
  | Attributes of { name : string; namespace : string option }

val create : Dom.element -> (batch -> unit) -> t option
(** Create a disconnected observer in the element's window. *)

val start : t -> unit
(** Observe attributes, child lists, and character data (with old text) in the
    entire edit subtree. *)

val stop : t -> unit
(** Disconnect and discard any undelivered records, as in the native API. *)

val take_records : t -> batch
(** Drain undelivered mutations in native order without invoking the callback. *)

val length : batch -> int
val get : batch -> int -> mutation
val target : mutation -> Dom.node
val change : mutation -> change
