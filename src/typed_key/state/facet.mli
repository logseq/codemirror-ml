(** Typed identities for CodeMirror State's extension configuration. *)

module Key : Codemirror_ml_typed_key.S
(** An identity can witness both facet indices when indexed by the product of
    the input and output types. *)

module State_field : Codemirror_ml_typed_key.S
module Compartment : Codemirror_ml_typed_key.S
