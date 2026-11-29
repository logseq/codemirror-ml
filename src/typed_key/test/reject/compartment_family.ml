open Codemirror_ml_state_typed_key
open Transaction

let compartment : unit Facet.Compartment.t = Facet.Compartment.create ()
let effect_key : unit State_effect.t = State_effect.create ()
let rejected = Facet.Compartment.same compartment effect_key
