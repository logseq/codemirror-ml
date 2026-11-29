(* Ported from Lezer common's parse.ts (MIT).
   Copyright (C) 2018 by Marijn Haverbeke and others. *)

type create_parse =
  Input.t -> Fragment.t list -> Range.t list -> Partial_parse.t

type parse_wrapper =
  Partial_parse.t ->
  Input.t ->
  Fragment.t list ->
  Range.t list ->
  Partial_parse.t

type t = { id : Parser_id.t; create_parse : create_parse }

let create create_parse = { id = Parser_id.create (); create_parse }
let id parser = parser.id
let create_parse parser = parser.create_parse

let with_wrapper parser wrap =
  create (fun input fragments ranges ->
      let inner = create_parse parser input fragments ranges in
      wrap inner input fragments ranges)

let start_parse ?(fragments = []) ?ranges parser input =
  let ranges =
    match ranges with
    | None -> [ Range.make ~from:0 ~to_:(Input.length input) ]
    | Some [] -> [ Range.make ~from:0 ~to_:0 ]
    | Some ranges -> ranges
  in
  create_parse parser input fragments ranges

let parse ?fragments ?ranges parser input =
  let partial = start_parse ?fragments ?ranges parser input in
  let rec finish () =
    match Partial_parse.advance partial with
    | Partial_parse.More -> finish ()
    | Partial_parse.Done tree -> tree
  in
  finish ()
