type ('key, 'a) t = {
  get : 'key -> 'a option;
  set : 'key -> 'a -> unit;
}

let create (type key) ?(hash = fun _ -> 0) () =
  let module Table = Ephemeron.K1.Make (struct
    type t = key

    let equal left right = left == right
    let hash = hash
  end) in
  let table = Table.create 16 in
  { get = Table.find_opt table; set = Table.replace table }

let get table = table.get
let set table = table.set
