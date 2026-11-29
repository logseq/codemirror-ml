(** Portable semantics of style-mod's [StyleModule]. Strings are UTF-8. A
    JavaScript adapter converts at its browser string boundary. *)

type t
(** A compiled style module. Each successful [create] call creates a distinct
    module for the purpose of mounting, even if another has the same rules. *)

type style = (string * value) list
(** Entries are supplied in source enumeration order. *)

and value =
  | Value of string  (** A serialized CSS value, including numeric spelling. *)
  | Rules of style  (** A nested selector or at-rule block. *)
  | Null  (** An omitted declaration. *)

type spec = (string * style option) list
(** A list of selectors with styles. An at-rule with [None] is a statement (for
    example, [("@import \"theme.css\"", None)]). *)

type error =
  | Non_primitive_property of string
      (** An object appeared in a regular rule under a key without [&]. *)

val create : ?finish:(string -> string) -> spec -> (t, error) result
(** Compile a style module. [finish] is applied to individual selectors after
    nesting expansion, excluding at-rules and the steps of keyframes. *)

val rules : t -> string list
(** Top-level CSS rules in serialization order. *)

val get_rules : t -> string
(** The CSS rules separated by newlines, with no trailing separator. *)

val new_name : unit -> string
(** Allocate a unique class name within the OCaml runtime using the upstream
    prefix and base-36 sequence, starting at one. *)

module Registry : sig
  type registry
  (** Portable ordering and nonce state. An adapter holds one per style sink. *)

  type update = { css_text : string option; nonce : string option }
  (** A replacement stylesheet and nonce for the adapter to apply. [None] means
      that field is unchanged. The adapter ensures the sink is attached on every
      mount independently of these changes. *)

  val create : unit -> registry

  val mount : registry -> ?nonce:string -> t list -> update
  (** Mount modules in cascade order. Modules already mounted remain in the
      registry. A later mount can move a module when its previous position
      conflicts with the newly requested order. An omitted or empty nonce leaves
      the current nonce unchanged.

      Ordering takes amortized time linear in the number of requested and
      visited modules. CSS is serialized only when module order changes. *)

  val insert_rules :
    registry -> insert_rule:(index:int -> string -> unit) -> t list -> unit
  (** Mount into an initially empty CSSOM sheet. Calls [insert_rule] in
      upstream order for each new or moved module. Existing rules stay in
      the sheet. If an insertion raises, the registry retains the module
      placement and the sheet retains the rules already inserted.
      Use a separate registry for each sheet and style tag. *)
end

module Style_spec = Style_spec
