open Codemirror_ml_state

let annotation : int Annotation.key = Annotation.define ()
let effect_key : int State_effect.key = State_effect.define ()
let rejected = Annotation.get annotation (State_effect.of_ effect_key 42)
