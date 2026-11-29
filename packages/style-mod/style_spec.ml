module Color = struct
  type rgba = { red : int; green : int; blue : int; alpha : int }
  type hex = { literal : string; channels : rgba }
  type t = Hex of hex | Black | Transparent

  let is_hex_digit = function
    | '0' .. '9' | 'a' .. 'f' | 'A' .. 'F' -> true
    | _ -> false

  let of_hex literal =
    let length = String.length literal in
    if
      (not (List.mem length [ 4; 5; 7; 9 ]))
      || literal.[0] <> '#'
      || not (String.for_all is_hex_digit (String.sub literal 1 (length - 1)))
    then Error (`Invalid_hex literal)
    else
      let width = if length <= 5 then 1 else 2 in
      let channel offset =
        let text = String.sub literal (1 + (offset * width)) width in
        let value = int_of_string ("0x" ^ text) in
        if width = 1 then value * 17 else value
      in
      let channels =
        {
          red = channel 0;
          green = channel 1;
          blue = channel 2;
          alpha = (if length = 5 || length = 9 then channel 3 else 255);
        }
      in
      Ok (Hex { literal; channels })

  let hex_literal hex = hex.literal

  let rgba = function
    | Hex hex -> hex.channels
    | Black -> { red = 0; green = 0; blue = 0; alpha = 255 }
    | Transparent -> { red = 0; green = 0; blue = 0; alpha = 0 }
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

let css_color = function
  | Color.Hex hex -> Color.hex_literal hex
  | Black -> "black"
  | Transparent -> "transparent"

let css_border = function
  | No_border -> "none"
  | Solid { width_px; color } ->
      string_of_int width_px ^ "px solid " ^ css_color color

let css_declaration = function
  | Foreground color -> ("color", css_color color)
  | Background color -> ("background-color", css_color color)
  | Caret_color color -> ("caret-color", css_color color)
  | Border_left_color color -> ("border-left-color", css_color color)
  | Border_top_color color -> ("border-top-color", css_color color)
  | Border_bottom_color color -> ("border-bottom-color", css_color color)
  | Border border -> ("border", css_border border)
  | Border_top border -> ("border-top", css_border border)
  | Border_bottom border -> ("border-bottom", css_border border)
  | Outline border -> ("outline", css_border border)
  | Font_weight Bold -> ("font-weight", "bold")
  | Font_style Italic -> ("font-style", "italic")
  | Text_decoration Underline -> ("text-decoration", "underline")
  | Text_decoration Line_through -> ("text-decoration", "line-through")

let to_css = List.map css_declaration
