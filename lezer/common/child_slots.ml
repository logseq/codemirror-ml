type 'a chunk =
  | Leaf of 'a array
  | Branch of { stride : int; children : 'a chunk array }

type 'a t = { length : int; root : 'a chunk }

let fanout = 32

let of_array array =
  let rec build start length =
    if length <= fanout then Leaf (Array.sub array start length)
    else
      let rec stride_for stride =
        if (length - 1) / stride < fanout then stride
        else stride_for (stride * fanout)
      in
      let stride = stride_for fanout in
      let children =
        Array.init
          (1 + ((length - 1) / stride))
          (fun i ->
            let offset = i * stride in
            build (start + offset) (min stride (length - offset)))
      in
      Branch { stride; children }
  in
  let length = Array.length array in
  { length; root = build 0 length }

let length t = t.length

let rec chunk_get root index =
  match root with
  | Leaf values -> values.(index)
  | Branch { stride; children } ->
      chunk_get children.(index / stride) (index mod stride)

let get t index = chunk_get t.root index

let set t index value =
  let rec update root index =
    match root with
    | Leaf values ->
        if values.(index) == value then root
        else
          let values = Array.copy values in
          values.(index) <- value;
          Leaf values
    | Branch { stride; children } ->
        let slot = index / stride in
        let old = children.(slot) in
        let child = update old (index mod stride) in
        if child == old then root
        else
          let children = Array.copy children in
          children.(slot) <- child;
          Branch { stride; children }
  in
  let root = update t.root index in
  if root == t.root then t else { t with root }

let fold_left f acc t =
  let rec fold acc = function
    | Leaf values -> Array.fold_left f acc values
    | Branch { children; _ } -> Array.fold_left fold acc children
  in
  fold acc t.root

let exists f t =
  let rec loop = function
    | Leaf values -> Array.exists f values
    | Branch { children; _ } -> Array.exists loop children
  in
  loop t.root

let to_array t =
  match t.root with
  | Leaf values -> Array.copy values
  | Branch _ ->
      let result = Array.make t.length (get t 0) in
      let rec copy offset = function
        | Leaf values ->
            let length = Array.length values in
            Array.blit values 0 result offset length;
            offset + length
        | Branch { children; _ } -> Array.fold_left copy offset children
      in
      ignore (copy 0 t.root);
      result
