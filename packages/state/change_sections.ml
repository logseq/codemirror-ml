(* Ported from @codemirror/state 6.7.6 (src/change.ts).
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

type layout = (int * int) list
type t = { layout : layout; insertions : (int -> Text.t option) option }

let of_layout layout = { layout; insertions = None }
let with_layout layout payload = { layout; insertions = Some payload }
let layout t = t.layout
let has_payloads t = Option.is_some t.insertions

let payload t index =
  match t.insertions with None -> None | Some lookup -> lookup index

type part = { old_length : int; inserted_length : int; text : Text.t option }

let with_payloads parts =
  let layout =
    List.map (fun part -> (part.old_length, part.inserted_length)) parts
  in
  let insertions = Array.of_list (List.map (fun part -> part.text) parts) in
  with_layout layout (Array.get insertions)

let to_set_json t =
  let encode index (length, inserted) =
    let length = Json.Int length in
    if inserted < 0 then length
    else if inserted = 0 then Json.Array [ length ]
    else
      match payload t index with
      | Some text ->
          Json.Array
            (length
            :: List.map (fun line -> Json.String line) (Text.to_lines text))
      | None -> assert false
  in
  Json.Array (List.mapi encode t.layout)

let concat_texts_rev = function
  | [] -> Text.empty
  | [ text ] -> text
  | [ last; first ] -> Text.append first last
  | texts ->
      (* Join single-line runs in pairs to keep copies bounded and share
         chunks from large inserts. Keep multiline appends in document order
         because they also determine the outer line-tree structure. *)
      let append_line doc = function
        | [] -> doc
        | [text] -> Text.append doc text
        | reversed ->
            let fragments = Array.of_list (List.rev reversed) in
            let rec join start count =
              if count = 1 then fragments.(start)
              else
                let half = count / 2 in
                Text.append (join start half) (join (start + half) (count - half))
            in
            Text.append doc (join 0 (Array.length fragments))
      in
      let rec append doc line = function
        | [] -> append_line doc line
        | text :: rest when Text.lines text = 1 ->
            append doc (text :: line) rest
        | text :: rest ->
            append (Text.append (append_line doc line) text) [] rest
      in
      append Text.empty [] (List.rev texts)

let push_text fragments = function
  | Some text when Text.length text > 0 -> text :: fragments
  | _ -> fragments

let finish_text = function
  | [] -> None
  | fragments -> Some (concat_texts_rev fragments)

type pending_part = {
  old_width : int;
  new_width : int;
  fragments : Text.t list;
}

type builder = { mutable parts : pending_part list; mutable size : int }

let builder () = { parts = []; size = 0 }
let is_empty builder = builder.size = 0

let add builder ?(join = false) old_length inserted_length text =
  if old_length <> 0 || inserted_length > 0 then
    match builder.parts with
    | last :: rest
      when join
           || (inserted_length <= 0 && last.new_width = inserted_length)
           || (old_length = 0 && last.old_width = 0) ->
        let new_width =
          if inserted_length <= 0 && last.new_width = inserted_length then
            inserted_length
          else last.new_width + inserted_length
        in
        builder.parts <-
          {
            old_width = last.old_width + old_length;
            new_width;
            fragments = push_text last.fragments text;
          }
          :: rest
    | parts ->
        builder.parts <-
          {
            old_width = old_length;
            new_width = inserted_length;
            fragments = push_text [] text;
          }
          :: parts;
        builder.size <- builder.size + 1

let finish ~with_text builder =
  let layout =
    List.rev_map (fun part -> (part.old_width, part.new_width)) builder.parts
  in
  if with_text then
    let inserted =
      Array.of_list
        (List.rev_map (fun part -> finish_text part.fragments) builder.parts)
    in
    with_layout layout (Array.get inserted)
  else of_layout layout

type cursor = {
  source : t;
  index : int;
  rest : layout;
  length : int;
  inserted : int;
  offset : int;
}

let next cursor =
  let index = cursor.index + 1 in
  match cursor.rest with
  | (length, inserted) :: rest ->
      { cursor with index; rest; length; inserted; offset = 0 }
  | [] -> { cursor with index; length = 0; inserted = -2; offset = 0 }

let start source =
  next
    {
      source;
      index = -1;
      rest = source.layout;
      length = 0;
      inserted = -2;
      offset = 0;
    }

let done_ cursor = cursor.inserted = -2
let text cursor = payload cursor.source cursor.index

let advance cursor length =
  if length = cursor.length then next cursor
  else
    {
      cursor with
      length = cursor.length - length;
      offset = cursor.offset + length;
    }

let new_length cursor =
  if cursor.inserted < 0 then cursor.length else cursor.inserted

let advance_new cursor length =
  if cursor.inserted = -1 then advance cursor length
  else if length = cursor.inserted then next cursor
  else
    {
      cursor with
      inserted = cursor.inserted - length;
      offset = cursor.offset + length;
    }

let iter_changes t ~individual f =
  let add_payload inserted index length =
    if length = 0 then inserted else push_text inserted (payload t index)
  in
  let rec adjacent end_a end_b inserted index = function
    | (length, replacement) :: rest when (not individual) && replacement >= 0 ->
        adjacent (end_a + length) (end_b + replacement)
          (add_payload inserted index replacement)
          (index + 1) rest
    | rest -> (end_a, end_b, inserted, index, rest)
  in
  let rec loop from_a from_b index = function
    | [] -> ()
    | (length, replacement) :: rest when replacement < 0 ->
        loop (from_a + length) (from_b + length) (index + 1) rest
    | (length, replacement) :: rest ->
        let to_a, to_b, inserted, index, rest =
          adjacent (from_a + length) (from_b + replacement)
            (add_payload [] index replacement)
            (index + 1) rest
        in
        f from_a to_a from_b to_b (finish_text inserted);
        loop to_a to_b index rest
  in
  loop 0 0 0 t.layout

let mismatched_lengths () = invalid_arg "Mismatched change set lengths"

let map ~before first second =
  let result = builder () in
  (* A change in the first stream can be processed in pieces. Emit its
     replacement text once, even when a change in the second stream covers it. *)
  let rec skip_second a emitted remaining =
    if remaining = 0 then (a, emitted)
    else if done_ a then mismatched_lengths ()
    else
      let piece = min a.length remaining in
      let emitted =
        if a.inserted >= 0 && emitted < a.index && a.length <= piece then (
          add result 0 a.inserted (text a);
          a.index)
        else emitted
      in
      skip_second (advance a piece) emitted (remaining - piece)
  in
  let rec consume_first b length remaining =
    if remaining = 0 then (b, length, remaining)
    else if b.inserted = -1 then
      let piece = min remaining b.length in
      consume_first (advance b piece) (length + piece) (remaining - piece)
    else if b.inserted = 0 && b.length < remaining then
      consume_first (next b) length (remaining - b.length)
    else (b, length, remaining)
  in
  let rec loop a b emitted =
    if (done_ a && b.length <> 0) || (done_ b && a.length <> 0) then
      mismatched_lengths ()
    else if a.inserted = -1 && b.inserted = -1 then (
      let length = min a.length b.length in
      add result length (-1) None;
      loop (advance a length) (advance b length) emitted)
    else if
      b.inserted >= 0
      && (a.inserted < 0 || emitted = a.index
         || a.offset = 0
            && (b.length < a.length || (b.length = a.length && not before)))
    then (
      (* Order competing changes by starting position, old length, then [before]. *)
      add result b.inserted (-1) None;
      let a, emitted = skip_second a emitted b.length in
      loop a (next b) emitted)
    else if a.inserted >= 0 then (
      let b, length, remaining = consume_first b 0 a.length in
      if emitted < a.index then add result length a.inserted (text a)
      else add result length 0 None;
      loop (advance a (a.length - remaining)) b a.index)
    else if not (done_ a && done_ b) then mismatched_lengths ()
  in
  loop (start first) (start second) (-1);
  finish ~with_text:(has_payloads first) result

let compose first second =
  let result = builder () in
  (* A section remains open while either of the overlapping edits still has
     content. Extend that section instead of creating a new mapping boundary. *)
  let rec loop a b join =
    if done_ a && done_ b then ()
    else if a.inserted = 0 then (
      add result ~join a.length 0 None;
      loop (next a) b join)
    else if b.length = 0 && not (done_ b) then (
      add result ~join 0 b.inserted (text b);
      loop a (next b) join)
    else if done_ a || done_ b then mismatched_lengths ()
    else
      let length = min (new_length a) b.length
      and previous_size = result.size in
      (if a.inserted = -1 then
         let inserted =
           if b.inserted = -1 then -1
           else if b.offset = 0 then b.inserted
           else 0
         in
         add result ~join length inserted
           (if inserted > 0 then text b else None)
       else
         let old_length = if a.offset = 0 then a.length else 0 in
         if b.inserted = -1 then
           let clipped =
             Option.map
               (fun text ->
                 Text.slice text ~from:a.offset ~to_:(a.offset + length) ())
               (text a)
           in
           add result ~join old_length length clipped
         else if b.offset = 0 then
           add result ~join old_length b.inserted (text b)
         else add result ~join old_length 0 None);
      let join =
        (a.inserted > length || (b.inserted >= 0 && b.length > length))
        && (join || result.size > previous_size)
      in
      loop (advance_new a length) (advance b length) join
  in
  loop (start first) (start second) false;
  finish ~with_text:(has_payloads first) result

let filter t ranges =
  let kept = builder () and removed = builder () in
  let rec consume cursor position boundary ~keep =
    if done_ cursor then (cursor, position)
    else
      let remaining =
        match boundary with
        | None -> cursor.length
        | Some boundary -> boundary - position
      in
      if remaining > 0 || (keep && remaining = 0 && cursor.length = 0) then (
        let length = min cursor.length remaining in
        let inserted =
          if cursor.inserted = -1 then -1
          else if cursor.offset = 0 then cursor.inserted
          else 0
        in
        if keep then (
          add removed length (-1) None;
          add kept length inserted (if inserted > 0 then text cursor else None))
        else (
          add kept length (-1) None;
          add removed length inserted None);
        consume (advance cursor length) (position + length) boundary ~keep)
      else (cursor, position)
  in
  let rec loop cursor position = function
    | [] -> ignore (consume cursor position None ~keep:true)
    | (from, to_) :: rest ->
        let cursor, position = consume cursor position (Some from) ~keep:true in
        let cursor, position = consume cursor position (Some to_) ~keep:false in
        loop cursor position rest
  in
  loop (start t) 0 ranges;
  (finish ~with_text:true kept, layout (finish ~with_text:false removed))

let json_int = function
  | Json.Int value -> Some value
  | Json.Float value when Float.is_finite value ->
      let converted = int_of_float value in
      if float_of_int converted = value then Some converted else None
  | _ -> None
