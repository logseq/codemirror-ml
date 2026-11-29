type ('custom, 'node) t = {
  clock : Clock.t;
  geometry : 'node Geometry.t;
  input : 'node Input.t;
  surface : ('custom, 'node) Surface.t;
}
