type point = { x : float; y : float }
type rect = { left : float; top : float; right : float; bottom : float }
type range = { from : int; to_ : int }
type direction = Left_to_right | Right_to_left
type affinity = Before | Neutral | After
type precision = Precise | Estimated
type hit = { pos : int; affinity : affinity }
type selection = { anchor : int; head : int; affinity : affinity }

type font_metrics = {
  text_height : float;
  line_height : float;
  average_char_width : float;
  ascent : float;
  descent : float;
}

type text_run = {
  text : Codemirror_unicode.Utf16.t;
  direction : direction;
  (** A run is a slice selected by the view. Its text holds UTF-16 code units. *)
}

type text_extent = { advance : float; height : float }

type cluster = { range : range; rect : rect; direction : direction }
type visual_row = { range : range; rect : rect; clusters : cluster list }


type viewport = {
  visible : rect;
  document_origin : point;
  scale : point;
  content_width : float;
  content_height : float;
  padding_top : float;
  padding_bottom : float;
  direction : direction;
  wrapping : bool;
}

type 'node scroll_target = {
  element : 'node option;
  bounds : rect;
  scale : point;
  offset : unit -> point;
  min_offset : point;
  max_offset : point;
  scroll_by : point -> point;
  scroll_x : bool;
  scroll_y : bool;
  stop_at_boundary : bool;
}

type 'node t = {
  font_metrics : 'node -> font_metrics option;
  measure_text : 'node -> text_run -> text_extent option;
  viewport : unit -> viewport option;
  hit_test : precision -> point -> hit option;
  caret_rect : affinity -> int -> rect option;
  grapheme_rect : int -> rect option;
  rect_for_range : range -> rect option;
  visual_rows : 'node -> visual_row list option;
  scroll_targets : unit -> 'node scroll_target list;
}
