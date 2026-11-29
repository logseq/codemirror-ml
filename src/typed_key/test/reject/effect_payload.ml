open Codemirror_ml_state.Transaction

let effect_key : int State_effect.t = State_effect.create ()
let rejected = State_effect.pack effect_key "wrong payload"
