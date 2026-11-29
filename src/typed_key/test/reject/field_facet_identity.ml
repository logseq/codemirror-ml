open Codemirror_ml_state

let field = State_field.define ~create:(fun _ -> "") ~update:(fun v _ -> v) ()
let facet : (int, int list) Facet.t = Facet.define_list ()
let rejected = Facet.from facet field
