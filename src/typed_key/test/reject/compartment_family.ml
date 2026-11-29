open Codemirror_ml_typed_key

let compartment : unit Compartment.t = Compartment.create ()
let effect_key : unit Effect.t = Effect.create ()
let rejected = Compartment.same compartment effect_key
