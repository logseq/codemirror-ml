(** Typed property keys for node types and individual trees. *)

type type_scope
type tree_scope
type _ scope = Type : type_scope scope | Tree : tree_scope scope
type ('scope, 'a) t
type 'scope binding
type 'scope store

val create :
  ?deserialize:(string -> 'a) ->
  ?combine:('a -> 'a -> 'a) ->
  unit ->
  (type_scope, 'a) t

val create_tree :
  ?deserialize:(string -> 'a) ->
  ?combine:('a -> 'a -> 'a) ->
  unit ->
  (tree_scope, 'a) t

val scope : ('scope, 'a) t -> 'scope scope

val deserialize : ('scope, 'a) t -> string -> 'a
(** Decode a property declared in a grammar. Raises [Invalid_argument] if the
    key was created without a deserializer. *)

val bind : ('scope, 'a) t -> 'a -> 'scope binding

val add :
  (type_scope, 'a) t ->
  ('node -> 'a option) ->
  'node ->
  type_scope binding option
(** Turn a property lookup into a source for node types. *)

val empty : 'scope store

val of_bindings : 'scope binding list -> 'scope store
(** Later bindings overwrite earlier bindings for the same key. *)

val get : ('scope, 'a) t -> 'scope store -> 'a option

val get_or : ('scope, 'a) t -> 'scope store -> default:'a -> 'a
(** Retrieve a payload or return [default], without allocating an option. *)

val bindings : 'scope store -> 'scope binding list
(** Stored bindings in property creation order. *)

val set : 'scope binding -> 'scope store -> 'scope store

val set_combining : type_scope binding -> type_scope store -> type_scope store
(** Like [set], using the key's combiner with the old and new values in that
    order when there is a previous value. *)

val closed_by : (type_scope, string list) t
val opened_by : (type_scope, string list) t
val group : (type_scope, string list) t

type isolate = Ltr | Rtl | Auto

val isolate : (type_scope, isolate) t
val context_hash : (tree_scope, int) t
val look_ahead : (tree_scope, int) t
