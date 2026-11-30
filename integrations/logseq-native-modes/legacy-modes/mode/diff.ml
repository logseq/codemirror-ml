(* From @codemirror/legacy-modes 6.5.5, mode/diff.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

let style text error =
  let first = if Text.length text = 0 then -1 else Text.get text 0 in
  match (first, error) with
  | 43, false -> Some "inserted"
  | 45, false -> Some "deleted"
  | 64, false -> Some "meta"
  | 43, true -> Some "error inserted"
  | 45, true -> Some "error deleted"
  | 64, true -> Some "error meta"
  | _, true -> Some "error"
  | _, false -> None

let token stream () =
  let text = Stream.string stream in
  let rec trailing index =
    if index > 0 then
      match Text.get text (index - 1) with
      | 9 | 32 -> trailing (index - 1)
      | _ -> index
    else index
  in
  let stop = if Stream.sol stream then trailing (Text.length text) else 0 in
  if stop = 0 then (
    Stream.skip_to_end stream;
    style text true)
  else (
    Stream.set_pos stream stop;
    style text false)

let diff =
  Mode.Parser.create ~name:"diff"
    ~start_state:(fun _ -> ())
    ~copy_state:Fun.id token
