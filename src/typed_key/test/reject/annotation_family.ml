open Codemirror_ml_state.Transaction

let annotation : int Annotation.t = Annotation.create ()
let effect_key : int State_effect.t = State_effect.create ()
let rejected = Annotation.project annotation (State_effect.pack effect_key 42)
