(* Adapted from @codemirror/lang-javascript 6.2.5, src/eslint.ts,
   a202a000e8d3d107d1c340db933d9f09a828308a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_state
module Language = Codemirror_ml_language.Language
module Lint = Codemirror_ml_lint.Lint

type severity = Warning | Error
type position = { line : int; column : int }
type fix = { from : int; to_ : int; text : Utf16.t }

type message = {
  position : position;
  end_position : position option;
  message : string;
  rule_id : string option;
  severity : severity;
  fix : fix option;
}

type source_type = Module

type default_config = {
  ecma_version : int;
  source_type : source_type;
  environments : string list;
  rules : (string * severity) list;
}

type 'config engine = {
  recommended_rules : unit -> string list;
  make_default_config : default_config -> 'config;
  verify : Utf16.t -> 'config -> message list;
}

type error = Invalid_position of position | Invalid_range of Lint.range

let default_config engine =
  engine.make_default_config
    {
      ecma_version = 2019;
      source_type = Module;
      environments = [ "browser"; "node"; "es6"; "es2015"; "es2017"; "es2020" ];
      rules = List.map (fun name -> (name, Error)) (engine.recommended_rules ());
    }

let translate doc ~offset ~dispatch message =
  let ( let* ) = Result.bind in
  let line = Text.line_bounds_at doc offset in
  let map_position position =
    let number = line.number + position.line - 1 in
    let column =
      position.column - 1 + if position.line = 1 then offset - line.from else 0
    in
    if position.line < 1 || position.column < 1 || number > Text.lines doc then
      Result.Error (Invalid_position position)
    else Ok ((Text.line_bounds doc number).from + column)
  in
  let* from = map_position message.position in
  let* to_ =
    match message.end_position with
    | Some position when position.column <> 1 -> map_position position
    | _ -> Ok from
  in
  let range = { Lint.from; to_ } in
  let source =
    match message.rule_id with None | Some "" -> "eslint" | Some id -> "eslint:" ^ id
  in
  let severity = match message.severity with Warning -> Lint.Warning | Error -> Lint.Error in
  let actions =
    match message.fix with
    | None -> []
    | Some fix ->
        let from_delta = fix.from + offset - from in
        let to_delta = fix.to_ + offset - from in
        let apply view (range : Lint.range) =
          let changes =
            Change_set.Edit
              {
                from = range.from + from_delta;
                to_ = Some (range.from + to_delta);
                insert = Some (Change_set.String fix.text);
              }
          in
          dispatch view (Transaction.spec ~changes ~scroll_into_view:true ())
        in
        [ { Lint.name = "fix"; button_class = None; apply } ]
  in
  Lint.create ~source ~severity ~message:message.message ~actions range
  |> Result.map_error (fun _ -> Invalid_range range)

let source ~language ?config engine ~state ~dispatch =
  let config = match config with Some config -> config | None -> default_config engine in
  fun view ->
    let state = state view in
    let doc = Editor_state.doc state in
    let rec lint_regions diagnostics = function
      | [] -> Ok (List.rev diagnostics)
      | region :: regions ->
          let { Lezer_common.Range.from; to_ } = region in
          let messages = engine.verify (Editor_state.slice_doc state ~from ~to_ ()) config in
          let rec lint_messages diagnostics = function
            | [] -> lint_regions diagnostics regions
            | message :: messages -> (
                match translate doc ~offset:from ~dispatch message with
                | Result.Error _ as error -> error
                | Ok diagnostic -> lint_messages (diagnostic :: diagnostics) messages)
          in
          lint_messages diagnostics messages
    in
    lint_regions [] (Language.find_regions language state)
