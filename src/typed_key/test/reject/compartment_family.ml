open Codemirror_ml_state

let effect_key : unit State_effect.key = State_effect.define ()
let rejected = Compartment.of_ effect_key Extension.empty
