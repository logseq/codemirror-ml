(** Weak, physically keyed storage for heap-backed OCaml values.

    Shared Dune libraries depend on [weak_identity_map]. Native executables use
    its default implementation. Add [codemirror-ml.weak_identity_map_melange] to
    the Melange entry library or the [melange.emit] stanza's [libraries],
    including emit stanzas used by [@melange-tests].

    Synchronize access when sharing a table between OCaml domains. *)

type ('key, 'a) t

val create : ?hash:('key -> int) -> unit -> ('key, 'a) t
(** Create a table. On native and bytecode, [hash] should return a stable hash
    for the lifetime of each key. Omitting it uses a single hash bucket and
    supports keys whose contents change. Pass a hash of an immutable identity
    field for efficient native lookup. Melange hashes by identity. *)

val get : ('key, 'a) t -> 'key -> 'a option
val set : ('key, 'a) t -> 'key -> 'a -> unit
