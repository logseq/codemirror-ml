val run :
  now:(unit -> float) ->
  allocated:((unit -> unit) -> float) ->
  allocation_label:string ->
  unit
