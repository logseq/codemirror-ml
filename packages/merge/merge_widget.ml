module State = Codemirror_ml_state
module View = Codemirror_ml_view

type action = View.Editor_view.t -> pos:int -> bool

type node =
  | Text of State.Utf16.t
  | Element of {
      tag : string;
      attributes : (string * string) list;
      children : node list;
      on_mouse_down : action option;
      on_click : action option;
    }
  | Reveal of { placeholder : node; content : unit -> node list }

let element ?(attributes = []) ?on_mouse_down ?on_click tag children =
  Element { tag; attributes; children; on_mouse_down; on_click }

module Widget =
  View.Decoration.Widget.Make
    (struct
      type t = node * string option

      let equal (a, gutter_a) (b, gutter_b) = a == b && gutter_a = gutter_b
    end)
    ()

let widget ?estimated_height ?gutter_class node =
  Widget.create ?estimated_height (node, gutter_class)

let describe = Widget.content
