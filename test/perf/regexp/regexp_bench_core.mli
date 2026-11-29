val run :
  now:(unit -> float) ->
  collect:(unit -> unit) ->
  measure_allocations:((unit -> unit) -> float) ->
  memory_label:string ->
  unit
