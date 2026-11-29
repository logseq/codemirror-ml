open Codemirror_ml_typed_key

let field : int Field.t = Field.create ()
let facet : int Facet.t = Facet.create ()
let rejected = Field.same field facet
