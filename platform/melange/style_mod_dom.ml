(* Adapted from StyleSet in style-mod 4.1.5, src/style-mod.js.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT. *)

type stylesheet
type sheet_constructor
type ('key, 'value) weak_map
type decoder
type decoder_options

external weak_map : unit -> ('key, 'value) weak_map = "WeakMap" [@@mel.new]
external weak_get : ('key, 'value) weak_map -> 'key -> 'value option = "get"
[@@mel.send] [@@mel.return undefined_to_opt]
external weak_set : ('key, 'value) weak_map -> 'key -> 'value -> unit = "set" [@@mel.send]

external head : Dom.document -> Dom.element option = "head"
[@@mel.get] [@@mel.return null_to_opt]
external current_sheets : Dom.node -> stylesheet array option = "adoptedStyleSheets"
[@@mel.get] [@@mel.return nullable]
external set_sheets : Dom.node -> stylesheet array -> unit = "adoptedStyleSheets"
[@@mel.set]
external stylesheet_constructor : Dom.window -> sheet_constructor option = "CSSStyleSheet"
[@@mel.get] [@@mel.return nullable]
external create_stylesheet : sheet_constructor -> unit array -> stylesheet = "construct"
[@@mel.scope "Reflect"]
external insert_rule : stylesheet -> Js.String.t -> int -> unit = "insertRule" [@@mel.send]

external text_content : Dom.element -> Js.String.t -> unit = "textContent" [@@mel.set]
external get_attribute : Dom.element -> string -> Js.String.t option =
  "getAttribute"
[@@mel.send] [@@mel.return null_to_opt]

module Bytes_array = Js.Typed_array.Uint8Array

external decoder_options : ignoreBOM:bool -> decoder_options = "" [@@mel.obj]
external text_decoder : string -> decoder_options -> decoder = "TextDecoder" [@@mel.new]
external decode : decoder -> Bytes_array.t -> Js.String.t = "decode" [@@mel.send]
external allocate_bytes : int -> Bytes_array.t = "Uint8Array" [@@mel.new]

let decoder = lazy (text_decoder "utf-8" (decoder_options ~ignoreBOM:true))

let unicode_css css =
  (* Melange strings store OCaml bytes. ASCII already has the browser representation. *)
  let length = String.length css in
  let rec ascii index =
    index = length || (Char.code css.[index] < 128 && ascii (index + 1))
  in
  if ascii 0 then css
  else (
    let bytes = allocate_bytes length in
    for index = 0 to length - 1 do
      Bytes_array.unsafe_set bytes index (Char.code css.[index])
    done;
    decode (Lazy.force decoder) bytes)

type sink = Tag of Dom.element | Sheet of stylesheet
type style_set = { sink : sink; registry : Style_mod.Registry.registry }

let roots : (Dom.node, style_set) weak_map = weak_map ()
let adopted : (Dom.document, style_set) weak_map = weak_map ()

let create_style_set root root_node =
  let document = Dom.document_of_root root in
  let constructor =
    match root with
    | Dom.Document _ when Option.is_some (head document) -> None
    | _ -> (
        match current_sheets root_node with
        | None -> None
        | Some _ -> (
            match Dom.window document with
            | Some window -> stylesheet_constructor window
            | None -> Js.Exn.raiseTypeError "Missing defaultView for style-mod stylesheet"))
  in
  let style_set =
    match constructor with
    | None ->
        {
          sink = Tag (Dom.create_element document "style");
          registry = Style_mod.Registry.create ();
        }
    | Some create -> (
        match weak_get adopted document with
        | Some existing -> existing
        | None ->
            let created =
              {
                sink = Sheet (create_stylesheet create [||]);
                registry = Style_mod.Registry.create ();
              }
            in
            weak_set adopted document created;
            created)
  in
  weak_set roots root_node style_set;
  style_set

let node_of_root = function
  | Dom.Document document -> Dom.node_of_document document
  | Dom.Shadow_root shadow -> Dom.node_of_shadow_root shadow

let tag_target root root_node =
  match root with
  | Dom.Document document -> (
      match head document with
      | Some element -> Dom.node_of_element element
      | None -> root_node)
  | Dom.Shadow_root _ -> root_node

let mount root ?nonce modules =
  let root_node = node_of_root root in
  let style_set =
    match weak_get roots root_node with
    | Some set -> set
    | None -> create_style_set root root_node
  in
  match style_set.sink with
  | Tag element ->
      (match nonce with
      | Some value when value <> "" && get_attribute element "nonce" <> nonce ->
          Dom.set_attribute element "nonce" value
      | _ -> ());
      let update = Style_mod.Registry.mount style_set.registry modules in
      Option.iter (fun css -> text_content element (unicode_css css)) update.css_text;
      let node = Dom.node_of_element element in
      let target = tag_target root root_node in
      if not (Option.fold ~none:false ~some:(Dom.same_node target) (Dom.parent node)) then
        Dom.insert_before target node ~before:(Dom.first_child target)
  | Sheet sheet ->
      Style_mod.Registry.insert_rules style_set.registry modules
        ~insert_rule:(fun ~index rule -> insert_rule sheet (unicode_css rule) index);
      let sheets =
        match current_sheets root_node with
        | Some sheets -> sheets
        | None -> Js.Exn.raiseTypeError "Missing adoptedStyleSheets on an existing style-mod root"
      in
      if not (Array.exists (fun current -> current == sheet) sheets) then
        set_sheets root_node (Array.append [| sheet |] sheets)
