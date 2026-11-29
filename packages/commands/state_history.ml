(* Compatibility entry points for headless History callers. *)

type config = History.config

let configure = History.configure
let history = History.history
let isolate_history = History.isolate_history
let inverted_effects = History.inverted_effects

let transaction command state =
  let result = ref None in
  ignore (command ~state ~dispatch:(fun tr -> result := Some tr));
  !result

let undo = transaction History.undo
let redo = transaction History.redo
