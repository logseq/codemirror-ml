(* Adapted from @lezer/go 1.0.1, src/tokens.js, at
   a419e05c2a992ffbb53411904ee02dde3e728b37. See LICENSE. *)

open Lezer_lr
open Parser_data.Terms
module Stream = Token.Input_stream

let semicolon =
  Token.external_ ~contextual:true (fun input stack ->
      let tracked = Stack.context stack = Some true in
      let rec scan offset = function
        | 32 | 9 -> scan (offset + 1) (Stream.peek input (offset + 1))
        | next ->
            if
              next = 41 || next = 125
              || (tracked
                 && (next < 0 || next = 10 || next = 13
                    || (next = 47 && Stream.peek input (offset + 1) = 47)))
            then Stream.accept_token input t_insertedSemi
      in
      scan 0 (Stream.next input))

let track_tokens =
  Stack.tracker ~start:false
    ~shift:(fun context term _ _ ->
      if term = t_space then context
      else
        term = t_IncDecOp || term = t_identifier || term = t_Rune
        || term = t_String || term = t_Number || term = t__break
        || term = t__continue || term = t__return || term = t_fallthrough
        || term = t_closeParen || term = t_closeBracket || term = t_closeBrace)
    ()
