(* Adapted from @codemirror/state 6.7.6, test/test-charcategory.ts, at upstream
   commit 651084c8a322b3a19b2bb3e00eee7d4a61d641af.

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

open Codemirror_ml_state

let cases : (string * (unit -> unit)) list =
  [
    ( "EditorState char categorizer categorises into alphanumeric",
      fun () ->
        let state = Editor_state.create () in
        assert (Editor_state.char_categorizer state 0 (Utf16.of_utf8 "1") = Char_category.Word);
        assert (Editor_state.char_categorizer state 0 (Utf16.of_utf8 "a") = Char_category.Word) );
    ( "EditorState char categorizer categorises into whitespace",
      fun () ->
        let state = Editor_state.create () in
        assert (Editor_state.char_categorizer state 0 (Utf16.of_utf8 " ") = Char_category.Space) );
    ( "EditorState char categorizer categorises into other",
      fun () ->
        let state = Editor_state.create () in
        assert (Editor_state.char_categorizer state 0 (Utf16.of_utf8 "/") = Char_category.Other);
        assert (Editor_state.char_categorizer state 0 (Utf16.of_utf8 "<") = Char_category.Other) );
  ]
