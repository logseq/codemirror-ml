open Codemirror_ml_typed_key

let effect_key : int Effect.t = Effect.create ()
let rejected = Effect.pack effect_key "wrong payload"
