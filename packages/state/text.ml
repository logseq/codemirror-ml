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

(* The outer tree groups logical lines. Within a long line, the AVL tree below
   keeps editing local and bounds how much storage a small fragment can retain. *)
module Line_content = struct
  type t =
    | Chunk of Utf16.t
    | Joined of { left : t; right : t; length : int; height : int }

  let chunk_size = 1024
  let empty = Chunk Utf16.empty
  let length = function Chunk text -> Utf16.length text | Joined part -> part.length
  let height = function Chunk _ -> 0 | Joined part -> part.height

  let join left right =
    Joined { left; right; length = length left + length right;
             height = 1 + max (height left) (height right) }

  let balance left right =
    match left, right with
    | Joined a, _ when a.height > height right + 1 ->
        (match a.right with
         | Joined b when height a.left < b.height ->
             join (join a.left b.left) (join b.right right)
         | _ -> join a.left (join a.right right))
    | _, Joined b when b.height > height left + 1 ->
        (match b.left with
         | Joined a when height b.right < a.height ->
             join (join left a.left) (join a.right b.right)
         | _ -> join (join left b.left) b.right)
    | _ -> join left right

  let rec append left right =
    if length left = 0 then right
    else if length right = 0 then left
    else
      match left, right with
      | Chunk a, Chunk b when length left + length right <= chunk_size ->
          Chunk (Utf16.append a b)
      | Joined a, _ when a.height > height right + 1 ->
          balance a.left (append a.right right)
      | _, Joined b when b.height > height left + 1 ->
          balance (append left b.left) b.right
      | _ -> join left right

  let of_slice text from count =
    let rec build from count chunks =
      if chunks <= 1 then
        (* [Utf16.sub] is a view. Take ownership so a one-unit Text slice
           cannot retain the entire original input. *)
        Chunk (Utf16.compact (Utf16.sub text from count))
      else
        let left_chunks = chunks / 2 in
        let left_count = left_chunks * chunk_size in
        join (build from left_count left_chunks)
          (build (from + left_count) (count - left_count) (chunks - left_chunks))
    in
    if count = 0 then empty
    else build from count (1 + ((count - 1) / chunk_size))

  let of_utf16 text = of_slice text 0 (Utf16.length text)

  (* [of_utf8_lines] returns line views that exactly partition one decoded
     document backing. Keeping those views avoids a second full-document copy;
     slices created later by edits still use the normal ownership rules. *)
  let rec of_shared_utf16 text =
    let count = Utf16.length text in
    if count = 0 then empty
    else if count <= chunk_size then Chunk text
    else
      let left_count = min (count / 2) chunk_size in
      let left_count = min left_count chunk_size in
      join (of_shared_utf16 (Utf16.sub text 0 left_count))
        (of_shared_utf16 (Utf16.sub text left_count (count - left_count)))

  let rec sub text from count =
    if count = 0 then empty
    else if count = length text then text
    else
      match text with
      | Chunk text -> Chunk (Utf16.sub text from count)
      | Joined part ->
          let left_length = length part.left in
          if from >= left_length then sub part.right (from - left_length) count
          else if count <= left_length - from then sub part.left from count
          else
            let left_count = left_length - from in
            append (sub part.left from left_count) (sub part.right 0 (count - left_count))

  let rec fragments text tail =
    match text with
    | Chunk text -> text :: tail
    | Joined part -> fragments part.left (fragments part.right tail)

  let to_utf16 = function
    | Chunk text -> text
    | Joined _ as text -> Utf16.concat (fragments text [])

  let rec next_chunk = function
    | [] -> None
    | Chunk text :: rest -> Some (text, rest)
    | Joined part :: rest -> next_chunk (part.left :: part.right :: rest)

  let rec chunk_at text start pos =
    match text with
    | Chunk text -> (start, text)
    | Joined part ->
        let middle = start + length part.left in
        if pos < middle then chunk_at part.left start pos
        else chunk_at part.right middle pos

  
let equal a b =
    let rec compare a a_pos a_rest b b_pos b_rest =
      let a_left = Utf16.length a - a_pos and b_left = Utf16.length b - b_pos in
      let size = min a_left b_left in
      Utf16.equal (Utf16.sub a a_pos size) (Utf16.sub b b_pos size)
      &&
      if a_left = b_left then compare_next a_rest b_rest
      else if a_left < b_left then
        match next_chunk a_rest with
        | Some (a, a_rest) -> compare a 0 a_rest b (b_pos + size) b_rest
        | None -> false
      else
        match next_chunk b_rest with
        | Some (b, b_rest) -> compare a (a_pos + size) a_rest b 0 b_rest
        | None -> false
    and compare_next a b =
      match next_chunk a, next_chunk b with
      | None, None -> true
      | Some (a, a_rest), Some (b, b_rest) -> compare a 0 a_rest b 0 b_rest
      | _ -> false
    in
    a == b
    || (length a = length b
        && match a, b with
           | Chunk a, Chunk b -> Utf16.equal a b
           | _ -> compare_next [a] [b])
end

type t = {
  length : int;
  lines : int;
  node : node;
}

and node = Leaf of Line_content.t array | Branch of t array

type line_bounds = { from : int; to_ : int; number : int }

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
  let length =
    Array.fold_left (fun acc line -> acc + Line_content.length line) (lines - 1) text
  in
  { length; lines; node = Leaf text }

let empty = leaf [| Line_content.empty |]

let rec flatten doc tail =
  match doc.node with
  | Leaf text -> Array.fold_right List.cons text tail
  | Branch children -> Array.fold_right flatten children tail

let to_lines doc = List.map Line_content.to_utf16 (flatten doc [])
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
  if count = 1 && Line_content.length text.(0) = 0 then empty
  else if count <= branch_factor then leaf text
  else
    let rec split start parts =
      if start = count then balance (List.rev parts)
      else
        let size = min branch_factor (count - start) in
        split (start + size) (leaf (Array.sub text start size) :: parts)
    in
    split 0 []

let of_lines text = of_line_array (Array.of_list (List.map Line_content.of_utf16 text))

let of_utf8 input =
  match Utf16.of_utf8_lines_result input with
  | Ok lines ->
      Ok
        (of_line_array
           (Array.of_list (List.map Line_content.of_shared_utf16 lines)))
  | Error _ as error -> error

let of_string ?line_separator text =
  let length = Utf16.length text in
  let segment start stop lines =
    Line_content.of_slice text start (stop - start) :: lines
  in
  let finish start lines =
    of_line_array (Array.of_list (List.rev (segment start length lines)))
  in
  match line_separator with
  | Some separator when Utf16.length separator = 1 ->
      let separator = Utf16.get separator 0 in
      let rec split start pos lines =
        if pos = length then finish start lines
        else
          let next = pos + 1 in
          if Utf16.get text pos = separator then split next next (segment start pos lines)
          else split start next lines
      in
      split 0 0 []
  | Some separator when Utf16.length separator > 0 ->
      let size = Utf16.length separator in
      if size > length then finish 0 []
      else
        (* Knuth–Morris–Pratt avoids rescanning repeated separator prefixes. *)
        let prefix = Array.make size 0 in
        let rec advance unit matched =
          if unit = Utf16.get separator matched then matched + 1
          else if matched = 0 then 0
          else advance unit prefix.(matched - 1)
        in
        for i = 1 to size - 1 do
          prefix.(i) <- advance (Utf16.get separator i) prefix.(i - 1)
        done;
        let rec split start pos matched lines =
          if pos = length then finish start lines
          else
            let matched = advance (Utf16.get text pos) matched in
            let next = pos + 1 in
            if matched = size then split next next 0 (segment start (next - size) lines)
            else split start next matched lines
        in
        split 0 0 0 []
  | _ ->
      let rec split start pos lines =
        if pos = length then finish start lines
        else
          let next = pos + 1 in
          match Utf16.get text pos with
          | 0x0a -> split next next (segment start pos lines)
          | 0x0d ->
              let next =
                if next < length && Utf16.get text next = 0x0a then next + 1 else next
              in
              split next next (segment start pos lines)
          | _ -> split start next lines
      in
      split 0 0 []

type line_target = Position of int | Number of int

let reaches target end_pos end_line =
  match target with
  | Position pos -> pos <= end_pos
  | Number number -> number <= end_line

let rec find_line doc target offset number describe =
  match doc.node with
  | Leaf text -> find_line_in_leaf text target 0 offset number describe
  | Branch children -> find_line_in_branch children target 0 offset number describe

and find_line_in_leaf text target index offset number describe =
  let line = text.(index) in
  let end_pos = offset + Line_content.length line in
  if reaches target end_pos number then describe offset end_pos number line
  else find_line_in_leaf text target (index + 1) (end_pos + 1) (number + 1) describe

and find_line_in_branch children target index offset number describe =
  let child = children.(index) in
  let end_pos = offset + child.length and end_line = number + child.lines - 1 in
  if reaches target end_pos end_line then find_line child target offset number describe
  else
    find_line_in_branch children target (index + 1) (end_pos + 1) (end_line + 1)
      describe

let describe_line from to_ number text =
  { from; to_; number; text = Line_content.to_utf16 text }

let describe_bounds from to_ number _ : line_bounds = { from; to_; number }

let find_line_at doc pos describe =
  if pos < 0 || pos > doc.length then
    invalid_arg (Printf.sprintf "Invalid position %d in document of length %d" pos doc.length);
  find_line doc (Position pos) 0 1 describe

let find_line_number doc number describe =
  if number < 1 || number > doc.lines then
    invalid_arg (Printf.sprintf "Invalid line number %d in %d-line document" number doc.lines);
  find_line doc (Number number) 0 1 describe

let line doc number = find_line_number doc number describe_line
let line_at doc pos = find_line_at doc pos describe_line
let line_bounds doc number = find_line_number doc number describe_bounds
let line_bounds_at doc pos = find_line_at doc pos describe_bounds

let chunk_at doc pos =
  if pos = doc.length then invalid_arg "Text.chunk_at";
  find_line_at doc pos (fun from to_ _ text ->
      if pos = to_ then (pos, lf) else Line_content.chunk_at text from pos)

let clip doc from to_ =
  let from = max 0 (min doc.length from) in
  (from, max from (min doc.length to_))

let slice_leaf text from to_ =
  let rec scan i pos acc =
    if i = Array.length text || pos > to_ then Array.of_list (List.rev acc)
    else
      let line = text.(i) in
      let end_pos = pos + Line_content.length line in
      let acc =
        if end_pos < from then acc
        else
          let start = max 0 (from - pos) in
          let size = min end_pos to_ - pos - start in
          Line_content.sub line start size :: acc
      in
      scan (i + 1) (end_pos + 1) acc
  in
  scan 0 0 []

let join_leaves left right =
  let last = Array.length left - 1 in
  let middle = Line_content.append left.(last) right.(0) in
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

type step = { value : Line_content.t; done_ : bool; line_break : bool }

let item ?(line_break = false) value = { value; done_ = false; line_break }
let blank_item = item Line_content.empty
let break_item = item ~line_break:true (Line_content.of_utf16 lf)
let end_of_cursor = { blank_item with done_ = true }

module Cursor = struct
  type t = {
    advance : int -> step;
    mutable current : step;
    mutable rendered : Utf16.t option;
  }

  let make advance = { advance; current = blank_item; rendered = None }

  let next ?(skip = 0) cursor =
    cursor.current <- cursor.advance skip;
    cursor.rendered <- None;
    cursor

  let content cursor = cursor.current.value
  let step cursor = cursor.current

  let value cursor =
    match cursor.rendered with
    | Some value -> value
    | None ->
        let value = Line_content.to_utf16 (content cursor) in
        cursor.rendered <- Some value;
        value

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
          if skip = 0 then break_item else advance dir (skip - 1))
        else
          let index = if forward then index else index - 1 in
          match top.doc.node with
          | Leaf text ->
              let value = text.(index) in
              let length = Line_content.length value in
              top.offset <- top.offset + delta;
              if length <= skip then advance dir (skip - length)
              else if skip = 0 then item value
              else
                let from = if forward then skip else 0 in
                item (Line_content.sub value from (length - skip))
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
        Line_content.length (advance opposite rewind).value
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
      let value = Cursor.content current in
      let length = Line_content.length value in
      pos := !pos + ((length + skip) * direction_step direction);
      if length = 0 || limit = 0 then end_of_cursor
      else if length <= limit then Cursor.step current
      else
        let offset = if forward then 0 else length - limit in
        item ~line_break:(Cursor.line_break current) (Line_content.sub value offset limit))

let iter_lines doc ?from ?(to_ = doc.lines + 1) () =
  let inner =
    match from with
    | None -> iter doc
    | Some number ->
        let start = (line_bounds doc number).from in
        let stop =
          if to_ = doc.lines + 1 then doc.length
          else if to_ <= 1 then 0
          else (line_bounds doc (to_ - 1)).to_
        in
        iter_range doc ~from:start ~to_:(max start stop) ()
  in
  let after_break = ref true and done_ = ref false in
  let rec advance skip =
    let cursor = Cursor.next ~skip inner in
    if Cursor.done_ cursor then (
      if !after_break then after_break := false else done_ := true;
      if !done_ then end_of_cursor else blank_item)
    else if Cursor.line_break cursor then
      if !after_break then (if !done_ then end_of_cursor else blank_item)
      else (
        after_break := true;
        advance 0)
    else (
      after_break := false;
      { (item (Cursor.content cursor)) with done_ = !done_ })
  in
  Cursor.make advance

let to_seq doc =
  fun () -> Cursor.to_seq (iter doc) ()

let slice_string doc ?(from = 0) ?(to_ = doc.length) ?(line_separator = lf) () =
  let from, to_ = clip doc from to_ in
  let cursor = iter_range doc ~from ~to_ () in
  let rec collect parts =
    let cursor = Cursor.next cursor in
    if Cursor.done_ cursor then Utf16.concat (List.fold_left prepend [] parts)
    else
      let part = if Cursor.line_break cursor then None else Some (Cursor.content cursor) in
      collect (part :: parts)
  and prepend tail = function
    | Some content -> Line_content.fragments content tail
    | None -> if Utf16.length line_separator = 0 then tail else line_separator :: tail
  in
  if from = to_ then Utf16.empty else collect []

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

exception Utf8_error of Codemirror_unicode.Utf16.utf16_error

let iter_fragments doc f =
  let rec line_content content =
    match content with
    | Line_content.Chunk text -> f text
    | Line_content.Joined part ->
        line_content part.left;
        line_content part.right
  in
  let rec node doc =
    match doc.node with
    | Leaf lines ->
        Array.iteri
          (fun index line ->
            if index > 0 then f lf;
            line_content line)
          lines
    | Branch children ->
        Array.iteri
          (fun index child ->
            if index > 0 then f lf;
            node child)
          children
  in
  node doc

let utf8_length doc =
  let total = ref 0 in
  try
    iter_fragments doc (fun fragment ->
      match Utf16.utf8_length_result fragment with
      | Ok length -> total := !total + length
      | Error error -> raise (Utf8_error error));
    Ok !total
  with Utf8_error error -> Error error

let write_utf8 doc bytes offset =
  let position = ref offset in
  try
    iter_fragments doc (fun fragment ->
      match Utf16.write_utf8_result bytes !position fragment with
      | Ok next -> position := next
      | Error error -> raise (Utf8_error error));
    Ok !position
  with Utf8_error error -> Error error

let to_utf8 doc =
  match utf8_length doc with
  | Error _ as error -> error
  | Ok length ->
      let bytes = Bytes.create length in
      match write_utf8 doc bytes 0 with
      | Error _ as error -> error
      | Ok written ->
          if written = length then Ok (Bytes.unsafe_to_string bytes)
          else invalid_arg "Text.to_utf8: inconsistent encoded length"

let equal a b =
  if a == b then true
  else if a.length <> b.length || a.lines <> b.lines then false
  else
    let start = shared_prefix a b Forward in
    let stop = a.length - shared_prefix a b Backward in
    let left = iter a and right = iter b in
    let rec compare pos skip =
      let left = Cursor.next ~skip left and right = Cursor.next ~skip right in
      let value = Cursor.content left in
      Cursor.line_break left = Cursor.line_break right
      && Cursor.done_ left = Cursor.done_ right
      && Line_content.equal value (Cursor.content right)
      && (let pos = pos + Line_content.length value in
          Cursor.done_ left || pos >= stop || compare pos 0)
    in
    compare start start
