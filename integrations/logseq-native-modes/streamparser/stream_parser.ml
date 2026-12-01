(* Callback contract from @codemirror/streamparser at
   9419d08a7c8559151f73545425e1953fb1d2e0f8.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

type ('state, 'language_data) t = {
  name : string;
  start_state : int -> 'state;
  token : String_stream.t -> 'state -> string option;
  blank_line : 'state -> int -> unit;
  copy_state : 'state -> 'state;
  indent : 'state -> String_stream.Text.t -> unit_width:int -> int option;
  indent_number : 'state -> String_stream.Text.t -> unit_width:int -> float option;
  language_data : 'language_data option;
  merge_tokens : bool;
  token_ends_in_bracket : ('state -> bool) option;
}

let create ?(name = "") ?(blank_line = fun _ _ -> ())
    ?(indent = fun _ _ ~unit_width:_ -> None) ?indent_number ?language_data
    ?(merge_tokens = true)
    ?token_ends_in_bracket
    ~start_state ~copy_state token =
  let indent_number = match indent_number with
    | Some callback -> callback
    | None -> fun state after ~unit_width ->
        Option.map float_of_int (indent state after ~unit_width)
  in
  { name; start_state; token; blank_line; copy_state; indent; indent_number;
    language_data; merge_tokens; token_ends_in_bracket }
