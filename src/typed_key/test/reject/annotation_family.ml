open Codemirror_ml_typed_key

let annotation : int Annotation.t = Annotation.create ()
let effect_key : int Effect.t = Effect.create ()
let rejected = Annotation.project annotation (Effect.pack effect_key 42)
