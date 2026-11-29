type range = { from : int; to_ : int }
type rect = { left : float; top : float; right : float; bottom : float }
type direction = Left_to_right | Right_to_left
type point = { x : float; y : float }
type hit = { pos : int; assoc : int }

type motion_geometry = {
  editor_rect : rect;
  content_rect : rect;
  scroll_rect : rect;
  scroll_client_height : float;
  scroll_height : float;
  window_inner_height : float;
}

type layout = {
  viewport : rect;
  document_origin : point;
  scale : point;
  content_width : float;
  content_height : float;
  editor_size : point;
  padding_top : float;
  padding_bottom : float;
  scroll_offset : float;
  scrolled_to_bottom : bool;
  line_height : float;
  char_width : float;
  text_height : float;
  wrapping : bool;
  direction : direction;
}

type render = {
  state : Codemirror_ml_state.Editor_state.t;
  changes : Codemirror_ml_state.Change_set.t option;
  viewport : range;
  visible_ranges : range list;
  render_ranges : range list;
  decorations : Decoration.set list;
  outer_decorations : Decoration.set list;
  line_gaps : Decoration.set;
  block_wrappers : Tile.Block_wrapper.set list;
  allow_block : (int -> bool) option;
  gap_rect : from:int -> to_:int -> rect;
}

let tile_ranges request =
  List.map
    (fun (range : range) -> (range.from, range.to_))
    request.render_ranges

let tile_decorations request =
  request.decorations
  @ (match request.outer_decorations with
    | [] -> []
    | sets -> [ Decoration.join sets ])
  @ [ request.line_gaps ]

type t = {
  request_frame : (unit -> unit) -> unit -> unit;
  set_timeout : delay_ms:float -> (unit -> unit) -> unit -> unit;
  defer : (unit -> unit) -> unit;
  now_ms : unit -> float;
  keymap_platform : Keymap.platform;
  sync_panels : Panel_ui.t list -> unit;
  panel_has_focus : field:string option -> string -> bool;
  focus_panel : string -> Panel_ui.focus -> unit;
  announce : Codemirror_ml_state.Utf16.t list -> unit;
  mount_styles : Style_mod.t list -> unit;
  read_layout : unit -> layout option;
  motion_geometry : unit -> motion_geometry option;
  word_boundaries : Codemirror_ml_state.Utf16.t -> int list option;
  measure_blocks : range -> Heightmap.measurement list;
  render : render -> bool;
  render_overlays : Overlay.t list -> bool;
  overlay_rect : id:string -> rect option;
  compare_text : (int array -> int array -> int) option;
  set_attributes :
    editor:View_attributes.t -> content:View_attributes.t -> unit;
  set_selection : Codemirror_ml_state.Selection_range.t -> unit;
  set_event_names : string list -> unit;
  has_focus : unit -> bool;
  has_overlay_focus : unit -> bool;
  focus : unit -> unit;
  hit_test : precise:bool -> point -> hit option;
  caret_rect : assoc:int -> int -> rect option;
  grapheme_rect : int -> rect option;
  line_direction : int -> direction option;
  adjust_scroll : [ `By of float | `To_bottom ] -> bool;
  scroll_into_view :
    Scroll_target.t -> [ `Unavailable | `Unchanged | `Scrolled ];
  destroy : unit -> unit;
}

let inert =
  {
    request_frame = (fun _ () -> ());
    set_timeout = (fun ~delay_ms:_ _ () -> ());
    defer = (fun callback -> callback ());
    now_ms = (fun () -> 0.);
    keymap_platform = Keymap.Other;
    sync_panels = (fun _ -> ());
    panel_has_focus = (fun ~field:_ _ -> false);
    focus_panel = (fun _ _ -> ());
    announce = (fun _ -> ());
    mount_styles = (fun _ -> ());
    read_layout = (fun () -> None);
    motion_geometry = (fun () -> None);
    word_boundaries = (fun _ -> None);
    measure_blocks = (fun _ -> []);
    render = (fun _ -> false);
    render_overlays = (fun _ -> false);
    overlay_rect = (fun ~id:_ -> None);
    compare_text = None;
    set_attributes = (fun ~editor:_ ~content:_ -> ());
    set_selection = (fun _ -> ());
    set_event_names = (fun _ -> ());
    has_focus = (fun () -> false);
    has_overlay_focus = (fun () -> false);
    focus = (fun () -> ());
    hit_test = (fun ~precise:_ _ -> None);
    caret_rect = (fun ~assoc:_ _ -> None);
    grapheme_rect = (fun _ -> None);
    line_direction = (fun _ -> None);
    adjust_scroll = (fun _ -> false);
    scroll_into_view = (fun _ -> `Unavailable);
    destroy = (fun () -> ());
  }
