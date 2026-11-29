open Codemirror_ml_state

let effect_key : int State_effect.key = State_effect.define ()
let rejected = State_effect.of_ effect_key "wrong payload"
