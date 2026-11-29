(* Ported from @codemirror/language src/stream-parser.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module String_stream = Codemirror_ml_streamparser.String_stream

module Tokenizer = Codemirror_ml_streamparser.Stream_parser

type token_error = Failed_to_advance

let read_token (parser : (_, _) Tokenizer.t) stream state =
  String_stream.set_start stream (String_stream.pos stream);
  let rec read remaining =
    let style = parser.token stream state in
    if String_stream.pos stream > String_stream.start stream then Ok style
    else if remaining = 1 then Error Failed_to_advance
    else read (remaining - 1)
  in
  read 10
