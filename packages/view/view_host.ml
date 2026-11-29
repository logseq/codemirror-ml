type range = { from : int; to_ : int }
type rect = { left : float; top : float; right : float; bottom : float }
type direction = Left_to_right | Right_to_left
type point = { x : float; y : float }
type hit = { pos : int; assoc : int }
type drop_cursor = Hidden | At of rect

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

module Tooltip_surface = struct
  module Key = Codemirror_ml_state.Typed_key

  type payload = Payload : 'a Key.t * 'a -> payload
  type 'a key = 'a Key.t

  let key = Key.create
  let pack key value = Payload (key, value)

  let unpack (type a) (key : a key) (Payload (other, value)) : a option =
    match Key.equal key other with Some Key.Refl -> Some value | None -> None

  type content =
    | Empty
    | Text of Codemirror_ml_state.Utf16.t
    | Custom of payload

  type node = payload
  type position = Fixed | Absolute
  type role = Tooltip | Hover | Section | Arrow

  type placement = {
    left : float;
    top : float;
    height : float option;
    above : bool;
    arrow_left : float;
    width : float;
    visible_height : float;
  }

  type geometry = {
    visible : rect;
    space : rect;
    parent : rect;
    scale : point;
    fixed_left : float;
    fixed_supported : bool;
  }

  type pointer =
    | Move of { at : point; in_content : bool; widget_pos : int option }
    | Leave of {
        target : node option;
        related : node option;
        toward_editor : bool;
      }

  let move_name = "tooltip.pointermove"
  let leave_name = "tooltip.pointerleave"
  let move : pointer View_event.key = View_event.define move_name
  let leave : pointer View_event.key = View_event.define leave_name

  type t = {
    container : payload option -> node;
    release_container : node -> unit;
    create : role -> content -> node;
    remove : node -> unit;
    sync : parent:node -> node list -> unit;
    contains : node -> node -> bool;
    position : node -> position -> unit;
    arrow : node -> bool -> unit;
    rect : node -> rect option;
    pointer_rect : node -> rect option;
    geometry :
      parent:node -> position:position -> first:node -> geometry option;
    place : node -> placement option -> unit;
    watch :
      node -> resize:(unit -> unit) -> leave:(bool -> unit) -> unit -> unit;
  }
end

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
  tooltip_surface : Tooltip_surface.t option;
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
  measure_drop_cursor : rect -> rect;
  draw_drop_cursor : drop_cursor option -> unit;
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
    tooltip_surface = None;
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
    measure_drop_cursor = Fun.id;
    draw_drop_cursor = (fun _ -> ());
    line_direction = (fun _ -> None);
    adjust_scroll = (fun _ -> false);
    scroll_into_view = (fun _ -> `Unavailable);
    destroy = (fun () -> ());
  }
