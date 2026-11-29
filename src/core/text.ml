(* Adapted from @codemirror/state 6.7.6, src/text.ts, at upstream commit
   651084c8a322b3a19b2bb3e00eee7d4a61d641af.

   MIT License

   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others

   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:

   The above copyright notice and this permission notice shall be included in
   all copies or substantial portions of the Software.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE. *)

type t = {
  length : int;
  lines : int;
  node : node;
}

and node = Leaf of Utf16.t array | Branch of t array

type line = { from : int; to_ : int; number : int; text : Utf16.t }

let branch_shift = 5
let branch_factor = 1 lsl branch_shift
let lf = Utf16.of_code_units [| 0x0a |]

let length doc = doc.length
let lines doc = doc.lines
let line_length line = line.to_ - line.from

let children doc =
  match doc.node with
  | Leaf _ -> None
  | Branch children -> Some (Array.to_list children)

let leaf text =
  let lines = Array.length text in
  let length = Array.fold_left (fun acc line -> acc + Utf16.length line) (lines - 1) text in
  { length; lines; node = Leaf text }

let empty = leaf [| Utf16.empty |]

let rec flatten doc tail =
  match doc.node with
  | Leaf text -> Array.fold_right List.cons text tail
  | Branch children -> Array.fold_right flatten children tail

let to_lines doc = flatten doc []
let to_json = to_lines

(* Adjacent children are separated by an implicit one-unit line break. *)
let rec balance parts =
  let length, lines =
    List.fold_left
      (fun (length, lines) part -> (length + part.length + 1, lines + part.lines))
      (-1, 0) parts
  in
  match parts with
  | [] -> empty
  | _ when lines < branch_factor ->
      leaf (Array.of_list (List.fold_right flatten parts []))
  | _ ->
      let chunk = max branch_factor (lines lsr branch_shift) in
      let min_chunk = chunk lsr 1 and max_chunk = chunk lsl 1 in
      let chunks = ref [] and pending = ref [] and pending_lines = ref 0 in
      let flush () =
        if !pending_lines <> 0 then (
          let part = match !pending with [part] -> part | parts -> balance (List.rev parts) in
          chunks := part :: !chunks;
          pending := [];
          pending_lines := 0)
      in
      let rec add child =
        match child.node, !pending with
        | Branch children, _ when child.lines > max_chunk ->
            Array.iter add children
        | _, _ when child.lines > min_chunk
                    && (!pending_lines > min_chunk || !pending_lines = 0) ->
            flush ();
            chunks := child :: !chunks
        | Leaf text, { node = Leaf last; lines = last_lines; _ } :: rest
          when child.lines + last_lines <= branch_factor ->
            pending := leaf (Array.append last text) :: rest;
            pending_lines := !pending_lines + child.lines
        | _ ->
            if !pending_lines + child.lines > chunk then flush ();
            pending := child :: !pending;
            pending_lines := !pending_lines + child.lines
      in
      List.iter add parts;
      flush ();
      match !chunks with
      | [chunk] -> chunk
      | chunks -> { length; lines; node = Branch (Array.of_list (List.rev chunks)) }

let of_line_array text =
  let count = Array.length text in
  if count = 0 then invalid_arg "A document must have at least one line";
  if count = 1 && Utf16.length text.(0) = 0 then empty
  else if count <= branch_factor then leaf text
  else
    let rec split start parts =
      if start = count then balance (List.rev parts)
      else
        let size = min branch_factor (count - start) in
        split (start + size) (leaf (Array.sub text start size) :: parts)
    in
    split 0 []

let of_lines text = of_line_array (Array.of_list text)

let of_string ?line_separator text =
  let length = Utf16.length text in
  let break_at =
    match line_separator with
    | Some separator when Utf16.length separator > 0 ->
        let size = Utf16.length separator in
        let rec matches pos index =
          index = size
          || (Utf16.get text (pos + index) = Utf16.get separator index
              && matches pos (index + 1))
        in
        fun pos -> if size <= length - pos && matches pos 0 then size else 0
    | _ ->
        fun pos ->
          match Utf16.get text pos with
          | 0x0a -> 1
          | 0x0d when pos + 1 < length && Utf16.get text (pos + 1) = 0x0a -> 2
          | 0x0d -> 1
          | _ -> 0
  in
  let rec split start pos lines =
    if pos = length then of_lines (List.rev (Utf16.sub text start (pos - start) :: lines))
    else
      let size = break_at pos in
      if size = 0 then split start (pos + 1) lines
      else
        let next = pos + size in
        split next next (Utf16.sub text start (pos - start) :: lines)
  in
  split 0 0 []

type line_target = Position of int | Number of int

let reaches target end_pos end_line =
  match target with
  | Position pos -> pos <= end_pos
  | Number number -> number <= end_line

let rec find_line doc target offset number =
  match doc.node with
  | Leaf text ->
      let rec scan index offset =
        let line = text.(index) in
        let end_pos = offset + Utf16.length line in
        let number = number + index in
        if reaches target end_pos number then { from = offset; to_ = end_pos; number; text = line }
        else scan (index + 1) (end_pos + 1)
      in
      scan 0 offset
  | Branch children ->
      let rec scan index offset number =
        let child = children.(index) in
        let end_pos = offset + child.length and end_line = number + child.lines - 1 in
        if reaches target end_pos end_line then find_line child target offset number
        else scan (index + 1) (end_pos + 1) (end_line + 1)
      in
      scan 0 offset number

let line_at doc pos =
  if pos < 0 || pos > doc.length then
    invalid_arg (Printf.sprintf "Invalid position %d in document of length %d" pos doc.length);
  find_line doc (Position pos) 0 1

let line doc number =
  if number < 1 || number > doc.lines then
    invalid_arg (Printf.sprintf "Invalid line number %d in %d-line document" number doc.lines);
  find_line doc (Number number) 0 1

let clip doc from to_ =
  let from = max 0 (min doc.length from) in
  (from, max from (min doc.length to_))

let slice_leaf text from to_ =
  let rec scan i pos acc =
    if i = Array.length text || pos > to_ then Array.of_list (List.rev acc)
    else
      let line = text.(i) in
      let end_pos = pos + Utf16.length line in
      let acc =
        if end_pos < from then acc
        else
          let start = max 0 (from - pos) in
          let size = min end_pos to_ - pos - start in
          Utf16.sub line start size :: acc
      in
      scan (i + 1) (end_pos + 1) acc
  in
  scan 0 0 []

let join_leaves left right =
  let last = Array.length left - 1 in
  let middle = Utf16.append left.(last) right.(0) in
  Array.init (last + Array.length right) (fun i ->
    if i < last then left.(i)
    else if i = last then middle
    else right.(i - last))

(* Open edges are decomposed down to leaves, so that the two boundary lines
   can be joined. Closed subtrees can be reused without traversing them. *)
let rec decompose doc from to_ ~join_left ~open_right parts =
  match doc.node with
  | Leaf text ->
      let fragment =
        if from <= 0 && to_ >= doc.length then doc
        else leaf (slice_leaf text (max 0 from) (min doc.length to_))
      in
      if join_left then
        match parts, fragment.node with
        | { node = Leaf left; _ } :: rest, Leaf right ->
            let joined = join_leaves left right in
            let count = Array.length joined in
            if count <= branch_factor then leaf joined :: rest
            else
              let middle = count / 2 in
              leaf (Array.sub joined middle (count - middle))
              :: leaf (Array.sub joined 0 middle) :: rest
        | _ -> assert false
      else fragment :: parts
  | Branch children ->
      let rec scan index pos parts =
        if index = Array.length children || pos > to_ then parts
        else
          let child = children.(index) in
          let end_pos = pos + child.length in
          let parts =
            if from > end_pos then parts
            else
              let child_join_left = join_left && pos <= from in
              let child_open_right = open_right && end_pos >= to_ in
              if pos >= from && end_pos <= to_ && not (child_join_left || child_open_right)
              then child :: parts
              else
                decompose child (from - pos) (to_ - pos)
                  ~join_left:child_join_left ~open_right:child_open_right parts
          in
          scan (index + 1) (end_pos + 1) parts
      in
      scan 0 0 parts

let replace_general doc from to_ text =
  let parts = decompose doc 0 from ~join_left:false ~open_right:true [] in
  let parts =
    if text.length = 0 then parts
    else decompose text 0 text.length ~join_left:true ~open_right:true parts
  in
  let parts = decompose doc to_ doc.length ~join_left:true ~open_right:false parts in
  balance (List.rev parts)

let rec replace_inner doc from to_ text =
  match doc.node, text.node with
  | Leaf original, Leaf inserted ->
      of_line_array
        (join_leaves (join_leaves (slice_leaf original 0 from) inserted)
           (slice_leaf original to_ doc.length))
  | Branch children, _ when text.lines < doc.lines ->
      let rec scan index pos =
        if index = Array.length children || pos > from then replace_general doc from to_ text
        else
          let child = children.(index) in
          let end_pos = pos + child.length in
          if from >= pos && to_ <= end_pos then
            let updated = replace_inner child (from - pos) (to_ - pos) text in
            let lines = doc.lines - child.lines + updated.lines in
            if updated.lines < (lines lsr (branch_shift - 1))
               && updated.lines > (lines lsr (branch_shift + 1))
            then
              let children = Array.copy children in
              children.(index) <- updated;
              { length = doc.length - (to_ - from) + text.length;
                lines;
                node = Branch children }
            else replace_general doc pos end_pos updated
          else scan (index + 1) (end_pos + 1)
      in
      scan 0 0
  | _ -> replace_general doc from to_ text

let replace doc ~from ~to_ text =
  let from, to_ = clip doc from to_ in
  replace_inner doc from to_ text

let append doc other = replace doc ~from:doc.length ~to_:doc.length other

let slice doc ~from ?(to_ = doc.length) () =
  let from, to_ = clip doc from to_ in
  balance (List.rev (decompose doc from to_ ~join_left:false ~open_right:false []))

type direction = Forward | Backward

type step = { value : Utf16.t; done_ : bool; line_break : bool }

let item ?(line_break = false) value = { value; done_ = false; line_break }
let end_of_cursor = { value = Utf16.empty; done_ = true; line_break = false }

module Cursor = struct
  type t = { advance : int -> step; mutable current : step }

  let make advance = { advance; current = item Utf16.empty }

  let next ?(skip = 0) cursor =
    cursor.current <- cursor.advance skip;
    cursor

  let value cursor = cursor.current.value
  let done_ cursor = cursor.current.done_
  let line_break cursor = cursor.current.line_break

  let rec to_seq cursor () =
    let cursor = next cursor in
    if done_ cursor then Seq.Nil
    else Seq.Cons (value cursor, to_seq cursor)
end

let direction_step = function Forward -> 1 | Backward -> -1

let node_size doc =
  match doc.node with Leaf text -> Array.length text | Branch children -> Array.length children

(* The low bit distinguishes the two sides of the break between slots.
   The remaining bits index the line or subtree that follows the break. *)
type frame = { doc : t; mutable offset : int }

let frame doc direction =
  { doc; offset = if direction = Forward then 1 else node_size doc lsl 1 }

let raw_cursor doc direction =
  let stack = ref [frame doc direction] in
  let rec advance dir skip =
    match !stack with
    | [] -> assert false
    | top :: rest ->
        let forward = dir = Forward in
        let delta = direction_step dir in
        let index = top.offset lsr 1 in
        if index = (if forward then node_size top.doc else 0) then
          match rest with
          | [] -> end_of_cursor
          | parent :: _ ->
              if forward then parent.offset <- parent.offset + 1;
              stack := rest;
              advance dir skip
        else if top.offset land 1 = (if forward then 0 else 1) then (
          top.offset <- top.offset + delta;
          if skip = 0 then item ~line_break:true lf else advance dir (skip - 1))
        else
          let index = if forward then index else index - 1 in
          match top.doc.node with
          | Leaf text ->
              let value = text.(index) in
              let length = Utf16.length value in
              top.offset <- top.offset + delta;
              if length <= skip then advance dir (skip - length)
              else if skip = 0 then item value
              else
                let from = if forward then skip else 0 in
                item (Utf16.sub value from (length - skip))
          | Branch children ->
              let child = children.(index) in
              if skip > child.length then (
                top.offset <- top.offset + delta;
                advance dir (skip - child.length))
              else (
                if not forward then top.offset <- top.offset - 1;
                stack := frame child dir :: !stack;
                advance dir skip)
  in
  Cursor.make (fun skip ->
    let skip =
      if skip >= 0 then skip
      else
        let opposite = if direction = Forward then Backward else Forward in
        let rewind = if skip = min_int then max_int else -skip in
        Utf16.length (advance opposite rewind).value
    in
    advance direction skip)

let iter ?(direction = Forward) doc = raw_cursor doc direction

let iter_range doc ~from ?(to_ = doc.length) () =
  let direction = if from > to_ then Backward else Forward in
  let from, to_ = (min from to_, max from to_) in
  let inner = raw_cursor doc direction in
  let pos = ref (if direction = Forward then 0 else doc.length) in
  Cursor.make (fun skip ->
    let forward = direction = Forward in
    if (if forward then !pos >= to_ else !pos <= from) then end_of_cursor
    else
      let skip =
        if skip < 0 then max skip (from - !pos)
        else if skip > 0 then min skip (to_ - !pos)
        else 0
      in
      let skip = skip + max 0 (if forward then from - !pos else !pos - to_) in
      let limit = if forward then to_ - !pos else !pos - from in
      let skip = min limit skip in
      let limit = limit - skip in
      let current = Cursor.next ~skip inner in
      let value = Cursor.value current in
      let length = Utf16.length value in
      pos := !pos + ((length + skip) * direction_step direction);
      if length = 0 || limit = 0 then end_of_cursor
      else if length <= limit then item ~line_break:(Cursor.line_break current) value
      else
        let offset = if forward then 0 else length - limit in
        item ~line_break:(Cursor.line_break current) (Utf16.sub value offset limit))

let iter_lines doc ?from ?(to_ = doc.lines + 1) () =
  let inner =
    match from with
    | None -> iter doc
    | Some number ->
        let start = (line doc number).from in
        let stop =
          if to_ = doc.lines + 1 then doc.length
          else if to_ <= 1 then 0
          else (line doc (to_ - 1)).to_
        in
        iter_range doc ~from:start ~to_:(max start stop) ()
  in
  let after_break = ref true and done_ = ref false in
  let rec advance skip =
    let cursor = Cursor.next ~skip inner in
    if Cursor.done_ cursor then (
      if !after_break then after_break := false else done_ := true;
      { (item Utf16.empty) with done_ = !done_ })
    else if Cursor.line_break cursor then
      if !after_break then { (item Utf16.empty) with done_ = !done_ }
      else (
        after_break := true;
        advance 0)
    else (
      after_break := false;
      { (item (Cursor.value cursor)) with done_ = !done_ })
  in
  Cursor.make advance

let to_seq doc =
  fun () -> Cursor.to_seq (iter doc) ()

let slice_string doc ?(from = 0) ?(to_ = doc.length) ?(line_separator = lf) () =
  let from, to_ = clip doc from to_ in
  let cursor = iter_range doc ~from ~to_ () in
  let rec collect parts length =
    let cursor = Cursor.next cursor in
    if Cursor.done_ cursor then
      match parts with
      | [] -> Utf16.empty
      | [part] -> part
      | _ ->
          let units = Array.make length 0 in
          let offset = ref length in
          List.iter
            (fun part ->
              let part = Utf16.to_code_units part in
              let size = Array.length part in
              offset := !offset - size;
              Array.blit part 0 units !offset size)
            parts;
          Utf16.of_code_units units
    else
      let part = if Cursor.line_break cursor then line_separator else Cursor.value cursor in
      collect (part :: parts) (length + Utf16.length part)
  in
  collect [] 0

let to_string doc = slice_string doc ()

let rec shared_prefix a b direction =
  match a.node, b.node with
  | Branch a, Branch b ->
      let count = min (Array.length a) (Array.length b) in
      let index array i = if direction = Forward then i else Array.length array - i - 1 in
      let rec scan i length =
        if i = count then length
        else
          let left = a.(index a i) and right = b.(index b i) in
          if left == right then scan (i + 1) (length + left.length + 1)
          else length + shared_prefix left right direction
      in
      scan 0 0
  | _ -> 0

let equal a b =
  if a == b then true
  else if a.length <> b.length || a.lines <> b.lines then false
  else
    let start = shared_prefix a b Forward in
    let stop = a.length - shared_prefix a b Backward in
    let left = iter a and right = iter b in
    let rec compare pos skip =
      let left = Cursor.next ~skip left and right = Cursor.next ~skip right in
      let value = Cursor.value left in
      Cursor.line_break left = Cursor.line_break right
      && Cursor.done_ left = Cursor.done_ right
      && Utf16.equal value (Cursor.value right)
      && (let pos = pos + Utf16.length value in
          Cursor.done_ left || pos >= stop || compare pos 0)
    in
    compare start start
