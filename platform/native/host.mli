(** A native editor instance. Text is immutable and lossless UTF-16.
    The custom content and node parameters belong to the toolkit. *)

type ('custom, 'node) t = {
  clock : Clock.t;
  geometry : 'node Geometry.t;
  input : 'node Input.t;
  surface : ('custom, 'node) Surface.t;
}
