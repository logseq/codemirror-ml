(* Adapted from @codemirror/language 6.13.1, src/language.ts, at upstream commit
   21a38068286652eceb17d8e02da88cbed52f8263.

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
   FITNESS FOR A PARTICULAR PURPOSE AND NON INFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE. *)

module Text = Codemirror_ml_state.Text
module Utf16 = Codemirror_ml_state.Utf16
module Input = Lezer_common.Input

type cached_chunk = { from : int; to_ : int; text : Input.Text.t }

let empty = Input.Text.of_code_units [||]
let line_break = Input.Text.of_code_units [| 0x0a |]
let convert text = Input.Text.of_code_units (Utf16.to_code_units text)

let create doc =
  let length = Text.length doc in
  let cursor = Text.iter doc in
  (* The state cursor is positioned immediately after the cached chunk. *)
  let cached = ref { from = 0; to_ = 0; text = empty } in
  let chunk ~from =
    let from = max 0 from in
    if from >= length then empty
    else
      let previous = !cached in
      if from >= previous.from && from < previous.to_ then
        Input.Text.slice previous.text ~from:(from - previous.from)
          ~to_:(previous.to_ - previous.from)
      else
        let cursor = Text.Cursor.next ~skip:(from - previous.to_) cursor in
        let text =
          if Text.Cursor.line_break cursor then line_break
          else convert (Text.Cursor.value cursor)
        in
        cached := { from; to_ = from + Input.Text.length text; text };
        text
  in
  let read ~from ~to_ =
    let from = max 0 from and to_ = min length to_ in
    if from >= to_ then empty
    else
      let previous = !cached in
      if from >= previous.from && to_ <= previous.to_ then
        Input.Text.slice previous.text ~from:(from - previous.from)
          ~to_:(to_ - previous.from)
      else convert (Text.slice_string doc ~from ~to_ ())
  in
  Input.create ~length ~line_chunks:true ~chunk ~read
