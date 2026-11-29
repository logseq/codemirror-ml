(* Based on @codemirror/view src/domobserver.ts. MIT, Marijn Haverbeke
   and contributors. *)

type constructor
type observer

external intersection_observer : Dom.window -> constructor option
  = "IntersectionObserver"
[@@mel.get] [@@mel.return undefined_to_opt]

external resize_observer : Dom.window -> constructor option = "ResizeObserver"
[@@mel.get] [@@mel.return undefined_to_opt]

let create : constructor -> (unit -> unit) -> observer =
  [%mel.raw {|(Constructor, callback) => new Constructor(callback)|}]

external observe_element : observer -> Dom.element -> unit = "observe"
[@@mel.send]

external disconnect : observer -> unit = "disconnect" [@@mel.send]

let observe ~window ~scroller ~content on_change =
  let start constructor elements =
    Option.map
      (fun constructor ->
        let observer = create constructor on_change in
        List.iter (observe_element observer) elements;
        observer)
      (constructor window)
  in
  let intersection = start intersection_observer [ content ] in
  let resize = start resize_observer [ scroller; content ] in
  fun () ->
    Option.iter disconnect intersection;
    Option.iter disconnect resize
