open Codemirror_ml_state_typed_key.Facet

let field : int State_field.t = State_field.create ()
let facet : int Key.t = Key.create ()
let rejected = State_field.same field facet
