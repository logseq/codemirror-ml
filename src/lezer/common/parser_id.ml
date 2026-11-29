type t = unit ref

let create () = ref ()
let equal (left : t) (right : t) = left == right
