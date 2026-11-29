(** Metadata and identity for a grammar term. *)

type t
type prop_source = t -> Node_prop.type_scope Node_prop.binding option

type prop_spec =
  | Binding of Node_prop.type_scope Node_prop.binding
  | Source of prop_source

val define :
  ?name:string ->
  ?top:bool ->
  ?skipped:bool ->
  ?error:bool ->
  ?props:prop_spec list ->
  int ->
  t
(** Define a node type. Omit [name] to make it anonymous. Property sources
    receive the type under construction and can see earlier assignments. *)

val name : t -> string
val id : t -> int
val is_top : t -> bool
val is_skipped : t -> bool
val is_error : t -> bool
val is_anonymous : t -> bool
val none : t
val prop : t -> (Node_prop.type_scope, 'a) Node_prop.t -> 'a option
val prop_or : t -> (Node_prop.type_scope, 'a) Node_prop.t -> default:'a -> 'a
(** Retrieve a property or return [default], without allocating an option. *)

type selector = Name of string | Id of int

val matches : t -> selector -> bool
(** Match a node name, group name, or numeric grammar term ID. *)

val match_ : ?accept:('a -> bool) -> (string * 'a) list -> t -> 'a option
(** Compile selectors whose keys contain space-separated node and group names. A
    node's own name is checked first, followed by its groups in order. Later
    assignments to a name take precedence, using JavaScript property order for
    numeric keys. The optional [accept] predicate lets a caller importing
    JavaScript values reproduce the upstream truthiness check. In OCaml, every
    payload is accepted by default. *)

val extend : t -> prop_source list -> t
(** Apply sources in order. Each source sees the original type. Its result
    combines with earlier assignments according to the property's combiner. The
    original type is returned if no source applies. *)
