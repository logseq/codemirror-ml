type (_, _) equality = Refl : ('a, 'a) equality
module Key = Codemirror_ml_typed_key.Make ()

type 'a t = 'a Key.t
let create = Key.create
let id = Key.uid

let equal (type a b) (left : a t) (right : b t) : (a, b) equality option =
  match Key.same left right with
  | Some Type.Equal -> Some Refl
  | None -> None
