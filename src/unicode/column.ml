(* Ported from @codemirror/state 6.7.6, src/column.ts
   (651084c8a322b3a19b2bb3e00eee7d4a61d641af). See the repository LICENSE. *)

let tab = 0x0009
let tab_width tab_size column = tab_size - (column mod tab_size)

let count_column ?to_ ~tab_size text =
  if tab_size <= 0 then invalid_arg "Column.count_column: nonpositive tab size";
  let length = Utf16.length text in
  let stop =
    match to_ with Some offset -> min offset length | None -> length
  in
  let rec loop pos column =
    if pos >= stop then column
    else
      let next, width =
        if Utf16.get text pos = tab then (pos + 1, tab_width tab_size column)
        else (Grapheme.find_cluster_break text pos, 1)
      in
      if width > max_int - column then
        invalid_arg "Column.count_column: overflow";
      loop next (column + width)
  in
  loop 0 0

let find_column ?(strict = false) ~tab_size ~column text =
  if tab_size <= 0 then invalid_arg "Column.find_column: nonpositive tab size";
  let length = Utf16.length text in
  let rec loop pos remaining =
    if remaining <= 0 then Some pos
    else if pos = length then if strict then None else Some length
    else
      let width =
        if Utf16.get text pos = tab then tab_width tab_size (column - remaining)
        else 1
      in
      loop (Grapheme.find_cluster_break text pos) (remaining - width)
  in
  loop 0 column
