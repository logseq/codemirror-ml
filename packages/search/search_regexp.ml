(* The backend boundary follows CodeMirror search's regexp.ts at d1153bef.
   Copyright (C) 2018-2022 by Marijn Haverbeke and others. MIT licensed. *)

type capture = { text : Search_text.t; span : Search_text.span option }

type t = {
  span : Search_text.span;
  matched : Search_text.t;
  captures : capture option array;
  named_captures : (Search_text.t * capture option) list;
  input : Search_text.t;
  input_offset : int;
}

type cursor = unit -> t option

type 'error backend = {
  valid_pattern : Search_text.t -> bool;
  open_cursor :
    pattern:Search_text.t ->
    ignore_case:bool ->
    test:(t -> bool) ->
    from:int ->
    to_:int ->
    Search_text.t ->
    (cursor, 'error) result;
}
