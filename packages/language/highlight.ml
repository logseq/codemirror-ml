(* Ported from @codemirror/language src/highlight.ts at
   21a38068286652eceb17d8e02da88cbed52f8263.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

module Lezer = Codemirror_ml_lezer_highlight.Highlight
module Spec = Style_mod.Style_spec
module Theme = Codemirror_ml_view.Theme

module Highlight_style = struct
  type presentation = Class of string | Declarations of Spec.t
  type tag_style = { tags : Lezer.Tag.t list; presentation : presentation }
  type rule = { index : int; presentation : presentation }

  type t = {
    specs : tag_style list;
    rules : rule list;
    style : Lezer.Tag.t list -> rule list;
    theme_type : Theme.kind option;
    classes : string array;
    style_module : Style_mod.t option;
  }

  let define ?all ?theme_type specs =
    let all =
      match all with
      | None | Some (Class "") -> None
      | Some presentation -> Some { index = 0; presentation }
    in
    let first = if Option.is_some all then 1 else 0 in
    let bindings =
      List.mapi
        (fun offset (spec : tag_style) ->
          let presentation =
            match spec.presentation with
            | Class "" -> Declarations []
            | presentation -> presentation
          in
          (spec.tags, { index = first + offset; presentation }))
        specs
    in
    let tag_rules = List.map snd bindings in
    let rules =
      match all with Some rule -> rule :: tag_rules | None -> tag_rules
    in
    let css = ref [] in
    let classes =
      Array.of_list
        (List.map
           (fun rule ->
             match rule.presentation with
             | Class cls -> cls
             | Declarations declarations ->
                 let cls = Style_mod.new_name () in
                 let values =
                   List.map
                     (fun (name, value) -> (name, Style_mod.Value value))
                     (Spec.to_css declarations)
                 in
                 css := ("." ^ cls, Some values) :: !css;
                 cls)
           rules)
    in
    let style_module =
      match !css with
      | [] -> None
      | rules -> Some (Result.get_ok (Style_mod.create (List.rev rules)))
    in
    {
      specs;
      rules;
      style = Lezer.tag_highlighter ?all bindings;
      theme_type;
      classes;
      style_module;
    }

  let specs style = style.specs
  let rules style = style.rules
  let style style tags = style.style tags
  let style_module style = style.style_module
  let theme_type style = style.theme_type

  let to_highlighter ?scope style =
    Lezer.Highlighter.make ?scope () ~style:(fun tags ->
        match style.style tags with
        | [] -> None
        | [ rule ] -> Some style.classes.(rule.index)
        | rules ->
            Some
              (String.concat " "
                 (List.map (fun rule -> style.classes.(rule.index)) rules)))
end

type 'scope registration = {
  fallback : bool;
  scope : ('scope -> bool) option;
  highlight_style : Highlight_style.t;
}

let syntax_highlighting ?(fallback = false) ?scope highlight_style =
  { fallback; scope; highlight_style }

type match_ = { style : Highlight_style.t; rules : Highlight_style.rule list }
type 'scope active = 'scope registration list

let active_highlighters ~theme registrations =
  let primary =
    List.filter
      (fun registration ->
        (not registration.fallback)
        &&
        match registration.highlight_style.theme_type with
        | None -> true
        | Some required -> required = theme)
      registrations
  in
  match primary with
  | [] -> (
      match
        List.find_opt (fun registration -> registration.fallback) registrations
      with
      | None -> []
      | Some fallback -> [ fallback ])
  | _ -> primary

let highlighting_for_active ?scope active tags =
  List.filter_map
    (fun registration ->
      let in_scope =
        match (registration.scope, scope) with
        | None, _ -> true
        | Some predicate, Some scope -> predicate scope
        | Some _, None -> false
      in
      if in_scope then
        let style = registration.highlight_style in
        match Highlight_style.style style tags with
        | [] -> None
        | rules -> Some { style; rules }
      else None)
    active

let highlighting_for ~theme ?scope registrations tags =
  highlighting_for_active ?scope (active_highlighters ~theme registrations) tags

let default_highlight_style =
  let open Lezer.Tags in
  let open Spec in
  let rule tags declarations : Highlight_style.tag_style =
    { tags; presentation = Declarations declarations }
  in
  let color tags hex =
    rule tags [ Foreground (Result.get_ok (Color.of_hex hex)) ]
  in
  Highlight_style.define
    [
      color [ meta ] "#404740";
      rule [ link ] [ Text_decoration Underline ];
      rule [ heading ] [ Text_decoration Underline; Font_weight Bold ];
      rule [ emphasis ] [ Font_style Italic ];
      rule [ strong ] [ Font_weight Bold ];
      rule [ strikethrough ] [ Text_decoration Line_through ];
      color [ keyword ] "#708";
      color [ atom; bool; url; content_separator; label_name ] "#219";
      color [ literal; inserted ] "#164";
      color [ string; deleted ] "#a11";
      color [ regexp; escape; special string ] "#e40";
      color [ definition variable_name ] "#00f";
      color [ local variable_name ] "#30a";
      color [ type_name; namespace ] "#085";
      color [ class_name ] "#167";
      color [ special variable_name; macro_name ] "#256";
      color [ definition property_name ] "#00c";
      color [ comment ] "#940";
      color [ invalid ] "#f00";
    ]
