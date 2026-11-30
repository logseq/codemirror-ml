(* Delimiter precedence follows CodeMirror 5.65.18 mode/htmlembedded.
   Copyright (C) 2017 by Marijn Haverbeke and others. MIT. *)

open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Language = Codemirror_ml_language.Language

type region = Html | Script | Comment

let html = Node_type.define ~name:"Html" 1
let script = Node_type.define ~name:"Script" 2

let comment =
  let props =
    match
      Highlight.style_tags [ ("Comment", [ Highlight.Tags.block_comment ]) ]
    with
    | Ok source -> [ Node_type.Source source ]
    | Error _ -> invalid_arg "Invalid template highlight selector"
  in
  Node_type.define ~name:"Comment" ~props 3

let create data =
  let top =
    Node_type.define ~name:"Template" ~top:true
      ~props:[ Binding (Node_prop.bind Language.language_data_prop data) ]
      0
  in
  Parser.create (fun input _ ranges ->
      let first = (List.hd ranges).Range.from in
      let remaining = ref ranges and pos = ref first in
      let limit = ref max_int in
      let chunk = ref (Input.Text.of_code_units [||]) in
      let chunk_start = ref first in
      let start = ref first and region = ref Html and nodes = ref [] in
      let unit_at offset =
        let rel = offset - !chunk_start in
        if rel >= 0 && rel < Input.Text.length !chunk then
          Input.Text.get !chunk rel
        else (
          chunk := Input.chunk input ~from:offset;
          chunk_start := offset;
          Input.Text.get !chunk 0)
      in
      let at end_ delimiter =
        let length = String.length delimiter in
        let rec matches i =
          i = length
          || (unit_at (!pos + i) = Char.code delimiter.[i] && matches (i + 1))
        in
        !pos + length <= end_ && matches 0
      in
      let flush node to_ =
        if !start < to_ then (
          let tree = Tree.make node [||] ~length:(to_ - !start) in
          nodes := (!start - first, Tree.Node tree) :: !nodes)
      in
      let skip delimiter = pos := !pos + String.length delimiter in
      let switch next =
        region := next;
        start := !pos
      in
      let finish pos =
        let node =
          match !region with Html -> html | Script -> script | Comment -> comment
        in
        flush node pos;
        Partial_parse.Done
          (Tree.make top (Array.of_list (List.rev !nodes)) ~length:(pos - first))
      in
      let advance () =
        let budget = !pos + 4096 in
        let rec scan () =
          match !remaining with
          | [] -> finish !pos
          | _ when !pos >= !limit -> finish !pos
          | range :: rest when !pos >= range.Range.to_ ->
              remaining := rest;
              (match rest with next :: _ -> pos := next.Range.from | [] -> ());
              scan ()
          | _ when !pos >= budget -> Partial_parse.More
          | range :: _ ->
            let end_ = range.Range.to_ in
            let ch = unit_at !pos in
            (match !region with
            | Html when ch = Char.code '<' && at end_ "<%" ->
                flush html !pos;
                if at end_ "<%--" then (
                  switch Comment;
                  skip "<%--")
                else (
                  skip "<%";
                  switch Script)
            | Script when ch = Char.code '%' && at end_ "%>" ->
                flush script !pos;
                skip "%>";
                switch Html
            | Comment when ch = Char.code '-' && at end_ "--%>" ->
                skip "--%>";
                flush comment !pos;
                switch Html
            | _ -> incr pos);
            scan ()
        in
        scan ()
      in
      Partial_parse.create ~advance
        ~parsed_pos:(fun () -> !pos)
        ~stop_at:(fun pos -> limit := pos))
