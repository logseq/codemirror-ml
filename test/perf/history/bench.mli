val run :
  now_ms:(unit -> float) ->
  collect:(unit -> unit) ->
  retained_bytes:(unit -> float) ->
  ?allocated_bytes:(unit -> float) ->
  unit -> unit
