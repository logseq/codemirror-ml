type ('custom, 'node) t

val create :
  ('custom, 'node) Codemirror_ml_native.Surface.t -> ('custom, 'node) t

val update :
  ('custom, 'node) t ->
  layout:Codemirror_ml_view.View_host.layout option ->
  Codemirror_ml_view.Editor_view.t ->
  bool

val destroy : ('custom, 'node) t -> unit
