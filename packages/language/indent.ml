(* Ported from @codemirror/language src/indent.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Codemirror_ml_streamparser.String_stream
module Text = Stream.Text

type indent_unit = { whitespace : int; length : int }
type unit_error = Invalid_indent_unit of Text.t

let resolve_unit = function
  | [] -> Ok { whitespace = 0x20; length = 2 }
  | candidate :: _ ->
      let length = Text.length candidate in
      if length = 0 then Error (Invalid_indent_unit candidate)
      else
        let whitespace = Text.get candidate 0 in
        let rec homogeneous index =
          index = length
          || (Text.get candidate index = whitespace && homogeneous (index + 1))
        in
        if Stream.is_whitespace_code_unit whitespace && homogeneous 1 then
          Ok { whitespace; length }
        else Error (Invalid_indent_unit candidate)

let get_indent_unit ~tab_size unit =
  if unit.whitespace = 0x09 then tab_size * unit.length else unit.length

let indent_string ~tab_size unit ~columns =
  if tab_size <= 0 then invalid_arg "Indent.indent_string: nonpositive tab size";
  let columns = max 0 columns in
  let text =
    if unit.whitespace = 0x09 then
      let tabs = columns / tab_size in
      let spaces = columns mod tab_size in
      Text.init (tabs + spaces) (fun i -> if i < tabs then 0x09 else 0x20)
    else Text.init columns (fun _ -> unit.whitespace)
  in
  Result.get_ok text

module State = Codemirror_ml_state

exception Invalid_unit of Text.t

let unit_facet =
  State.Facet.define ~static:true
    ~combine:(fun values ->
      match resolve_unit values with
      | Ok unit -> unit
      | Error (Invalid_indent_unit text) -> raise (Invalid_unit text))
    ()

let state_indent_unit state =
  get_indent_unit ~tab_size:(State.Editor_state.tab_size state)
    (State.Editor_state.facet state unit_facet)

let state_indent_string state ~columns =
  indent_string ~tab_size:(State.Editor_state.tab_size state)
    (State.Editor_state.facet state unit_facet) ~columns

let on_input = State.Typed_key.create ()
