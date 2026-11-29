type step = More | Done of Tree.t

type t = {
  advance : unit -> step;
  parsed_pos : unit -> int;
  stop_at : int -> unit;
  mutable stopped_at : int option;
}

let create ~advance ~parsed_pos ~stop_at =
  { advance; parsed_pos; stop_at; stopped_at = None }

let advance parse = parse.advance ()
let parsed_pos parse = parse.parsed_pos ()
let stopped_at parse = parse.stopped_at

let stop_at parse pos =
  (match parse.stopped_at with
   | Some previous when pos > previous ->
       invalid_arg "Partial_parse.stop_at: cannot move the stop position later"
   | _ -> ());
  parse.stop_at pos;
  parse.stopped_at <- Some pos
