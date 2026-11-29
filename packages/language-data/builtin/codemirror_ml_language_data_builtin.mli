(** Connect the discovery catalog to the bundled editor language packages. *)

module Make (Async : Codemirror_ml_language.Language_description.Async) : sig
  module Catalog : module type of Codemirror_ml_language_data.Make (Async)

  val languages : ?fallback:'error Catalog.loader -> unit -> 'error Catalog.description list
  (** Language support is created when its catalog entry is first loaded.
      [fallback] resolves requests outside the bundled providers through the
      host's async interface. *)
end
