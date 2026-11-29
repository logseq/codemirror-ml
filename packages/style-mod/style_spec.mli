(** The backend-neutral subset of style-mod declarations used by the ported
    highlight styles and editor theme. *)

module Color : sig
  type hex
  type t = Hex of hex | Black | Transparent
  type rgba = { red : int; green : int; blue : int; alpha : int }

  val of_hex : string -> (t, [ `Invalid_hex of string ]) result
  (** Accepts CSS hex colors with 3, 4, 6, or 8 digits, including the initial
      [#]. The original spelling is preserved. *)

  val hex_literal : hex -> string

  val rgba : t -> rgba
  (** Channels in the range 0 to 255. *)
end

type font_weight = Bold
type font_style = Italic
type text_decoration = Underline | Line_through
type border = No_border | Solid of { width_px : int; color : Color.t }

type declaration =
  | Foreground of Color.t
  | Background of Color.t
  | Caret_color of Color.t
  | Border_left_color of Color.t
  | Border_top_color of Color.t
  | Border_bottom_color of Color.t
  | Border of border
  | Border_top of border
  | Border_bottom of border
  | Outline of border
  | Font_weight of font_weight
  | Font_style of font_style
  | Text_decoration of text_decoration

type t = declaration list

val to_css : t -> (string * string) list
(** Serialized CSS declarations in their original order. *)
