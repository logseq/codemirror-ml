(* Adapted from style-mod 4.1.5, src/style-mod.js, at
   https://code.haverbeke.berlin/marijn/style-mod/commit/016e312a96913014ac794434ab777cbd2c5c0344.
   Copyright (C) 2018 by Marijn Haverbeke and others. See LICENSE. *)

type t = { id : int; rules : string list; rule_count : int; sheet_bytes : int }

type style = (string * value) list
and value = Value of string | Rules of style | Null

type spec = (string * style option) list
type error = Non_primitive_property of string

let next_id = Atomic.make 0

let is_js_space = function
  | 0x0009 | 0x000A | 0x000B | 0x000C | 0x000D | 0x0020 | 0x00A0 | 0x1680
  | 0x2028 | 0x2029 | 0x202F | 0x205F | 0x3000 | 0xFEFF ->
      true
  | code -> 0x2000 <= code && code <= 0x200A

let split_selector selector =
  if String.starts_with ~prefix:"@" selector then [ selector ]
  else
    let size = String.length selector in
    let slice start stop = String.sub selector start (max 0 (stop - start)) in
    let rec scan offset depth quote start last rules =
      if offset >= size then List.rev (slice start last :: rules)
      else
        let character = String.get_utf_8_uchar selector offset in
        let code = Uchar.to_int (Uchar.utf_decode_uchar character) in
        let next = offset + Uchar.utf_decode_length character in
        if code = Char.code ',' && depth = 0 && quote = None then
          scan next depth quote next next (slice start last :: rules)
        else if is_js_space code then
          let start = if start = offset then next else start in
          scan next depth quote start last rules
        else
          let next, depth, quote =
            match selector.[offset] with
            | '\\' when next < size ->
                let escaped = String.get_utf_8_uchar selector next in
                (next + Uchar.utf_decode_length escaped, depth, quote)
            | ('\'' | '"') as ch ->
                let quote =
                  match quote with
                  | None -> Some ch
                  | Some previous when previous = ch -> None
                  | Some _ -> quote
                in
                (next, depth, quote)
            | ('[' | '(') when quote = None -> (next, depth + 1, quote)
            | (']' | ')') when quote = None -> (next, depth - 1, quote)
            | _ -> (next, depth, quote)
          in
          scan next depth quote start next rules
    in
    scan 0 0 None 0 0 []

let trim_start text =
  let size = String.length text in
  let rec first_non_space offset =
    if offset = size then offset
    else
      let character = String.get_utf_8_uchar text offset in
      if is_js_space (Uchar.to_int (Uchar.utf_decode_uchar character)) then
        first_non_space (offset + Uchar.utf_decode_length character)
      else offset
  in
  let start = first_non_space 0 in
  String.sub text start (size - start)

let replace_ampersand pattern selector =
  match String.index_opt pattern '&' with
  | None -> pattern
  | Some amp ->
      let buffer =
        Buffer.create (String.length pattern + String.length selector)
      in
      let suffix = amp + 1 in
      let suffix_length = String.length pattern - suffix in
      Buffer.add_substring buffer pattern 0 amp;
      (* In JavaScript the parent selector is the replacement string. *)
      let rec substitute i =
        if i < String.length selector then
          let token =
            if selector.[i] = '$' && i + 1 < String.length selector then
              match selector.[i + 1] with
              | '$' -> Some "$"
              | '&' -> Some "&"
              | '`' -> Some (String.sub pattern 0 amp)
              | '\'' -> Some (String.sub pattern suffix suffix_length)
              | _ -> None
            else None
          in
          match token with
          | Some replacement ->
              Buffer.add_string buffer replacement;
              substitute (i + 2)
          | None ->
              Buffer.add_char buffer selector.[i];
              substitute (i + 1)
      in
      substitute 0;
      Buffer.add_substring buffer pattern suffix suffix_length;
      Buffer.contents buffer

let expand_nested selectors pattern =
  let parts =
    match String.split_on_char ',' pattern with
    | [] -> []
    | first :: rest -> first :: List.map trim_start rest
  in
  List.concat_map
    (fun part -> List.map (replace_ampersand part) selectors)
    parts

let property_name name =
  if String.starts_with ~prefix:"--" name then name
  else
    let limit =
      Option.value (String.index_opt name '_') ~default:(String.length name)
    in
    let buffer = Buffer.create limit in
    for i = 0 to limit - 1 do
      match name.[i] with
      | 'A' .. 'Z' as ch ->
          Buffer.add_char buffer '-';
          Buffer.add_char buffer (Char.lowercase_ascii ch)
      | ch -> Buffer.add_char buffer ch
    done;
    Buffer.contents buffer

let at_word selector =
  let rec word_end i =
    if i = String.length selector then i
    else
      match selector.[i] with
      | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> word_end (i + 1)
      | _ -> i
  in
  if String.starts_with ~prefix:"@" selector then
    let stop = word_end 1 in
    if stop > 1 then Some (String.sub selector 1 (stop - 1)) else None
  else None

type css = Literal of string | Block of string * css list

let serialize css =
  let buffer = Buffer.create 64 in
  let rec write = function
    | Literal text -> Buffer.add_string buffer text
    | Block (selectors, children) ->
        Buffer.add_string buffer selectors;
        Buffer.add_string buffer " {";
        write_children children;
        Buffer.add_char buffer '}'
  and write_children = function
    | [] -> ()
    | [ child ] -> write child
    | child :: rest ->
        write child;
        Buffer.add_char buffer ' ';
        write_children rest
  in
  write css;
  Buffer.contents buffer

let create ?(finish = Fun.id) spec =
  let ( let* ) = Result.bind in
  let rec render selectors value target ~inside_keyframes =
    let first = List.hd selectors in
    let at = at_word first in
    let keyframes = at = Some "keyframes" in
    match (at, value) with
    | Some _, Null -> Ok (Literal (first ^ ";") :: target)
    | _ ->
        let entries =
          match value with Rules style -> style | Null | Value _ -> []
        in
        let rec render_entries local target = function
          | [] -> Ok (local, target)
          | (name, value) :: rest when String.contains name '&' ->
              let* target =
                render
                  (expand_nested selectors name)
                  value target ~inside_keyframes:false
              in
              render_entries local target rest
          | (name, (Rules _ as value)) :: rest ->
              if at = None then Error (Non_primitive_property name)
              else
                let* local =
                  render (split_selector name) value local
                    ~inside_keyframes:keyframes
                in
                render_entries local target rest
          | (_, Null) :: rest -> render_entries local target rest
          | (name, Value value) :: rest ->
              let declaration = property_name name ^ ": " ^ value ^ ";" in
              render_entries (Literal declaration :: local) target rest
        in
        let* local, target = render_entries [] target entries in
        if local = [] && not keyframes then Ok target
        else
          let selectors =
            if at = None && not inside_keyframes then List.map finish selectors
            else selectors
          in
          Ok (Block (String.concat ", " selectors, List.rev local) :: target)
  in
  let rec compile target = function
    | [] ->
        let rules = List.rev_map serialize target in
        let sheet_bytes =
          match rules with
          | [] -> 1
          | _ ->
              List.fold_left
                (fun bytes rule -> bytes + String.length rule + 1)
                0 rules
        in
        Ok
          {
            id = Atomic.fetch_and_add next_id 1;
            rules;
            rule_count = List.length rules;
            sheet_bytes;
          }
    | (selector, style) :: rest ->
        let value =
          match style with Some style -> Rules style | None -> Null
        in
        let* target =
          render (split_selector selector) value target ~inside_keyframes:false
        in
        compile target rest
  in
  compile [] spec

let rules style = style.rules
let get_rules style = String.concat "\n" (rules style)
let count = Atomic.make 1

let new_name () =
  let digits = "0123456789abcdefghijklmnopqrstuvwxyz" in
  let rec push_digits buffer number =
    if number >= 36 then push_digits buffer (number / 36);
    Buffer.add_char buffer digits.[number mod 36]
  in
  let buffer = Buffer.create 10 in
  Buffer.add_string buffer "\u{037C}";
  push_digits buffer (Atomic.fetch_and_add count 1);
  Buffer.contents buffer

module Registry = struct
  type link = {
    style : t option;
    mutable previous : link;
    mutable next : link;
    mutable visited : unit ref;
  }

  type registry = {
    root : link;
    links : (int, link) Hashtbl.t;
    mutable current_nonce : string option;
    mutable sheet_bytes : int;
  }

  type update = { css_text : string option; nonce : string option }

  let create () =
    let rec root =
      { style = None; previous = root; next = root; visited = ref () }
    in
    { root; links = Hashtbl.create 16; current_nonce = None; sheet_bytes = 0 }

  let detach link =
    link.previous.next <- link.next;
    link.next.previous <- link.previous

  let insert_before link next =
    let previous = next.previous in
    link.previous <- previous;
    link.next <- next;
    previous.next <- link;
    next.previous <- link

  let css_text registry =
    let buffer = Buffer.create registry.sheet_bytes in
    let rec write link =
      match link.style with
      | None -> Buffer.contents buffer
      | Some style ->
          (match style.rules with
          | [] -> Buffer.add_char buffer '\n'
          | rules ->
              List.iter
                (fun rule ->
                  Buffer.add_string buffer rule;
                  Buffer.add_char buffer '\n')
                rules);
          write link.next
    in
    write registry.root.next

  let reorder registry ~on_existing ~on_insert modules =
    let stamp = ref () in
    (* The cursor separates the scanned prefix from the untouched suffix. A
       stamp marks prefix membership without rescanning it on a conflict. *)
    let rec advance current stop =
      current.visited <- stamp;
      Option.iter on_existing current.style;
      if current == stop then current.next else advance current.next stop
    in
    let rec place cursor changed = function
      | [] -> changed
      | style :: rest -> (
          match Hashtbl.find registry.links style.id with
          | link when link.visited != stamp ->
              place (advance cursor link) changed rest
          | link ->
              detach link;
              insert_before link cursor;
              on_insert style;
              place cursor true rest
          | exception Not_found ->
              let link =
                {
                  style = Some style;
                  previous = cursor.previous;
                  next = cursor;
                  visited = stamp;
                }
              in
              Hashtbl.add registry.links style.id link;
              insert_before link cursor;
              registry.sheet_bytes <- registry.sheet_bytes + style.sheet_bytes;
              on_insert style;
              place cursor true rest)
    in
    place registry.root.next false modules

  let mount registry ?nonce modules =
    let nonce =
      match nonce with
      | Some value when value <> "" && nonce <> registry.current_nonce ->
          registry.current_nonce <- nonce;
          nonce
      | _ -> None
    in
    let changed = reorder registry ~on_existing:ignore ~on_insert:ignore modules in
    { css_text = (if changed then Some (css_text registry) else None); nonce }

  let insert_rules registry ~insert_rule modules =
    let position = ref 0 in
    let on_existing style = position := !position + style.rule_count in
    let on_insert style =
      (* CSSOM keeps existing rules, even when their module moves. *)
      List.iter
        (fun rule ->
          insert_rule ~index:!position rule;
          incr position)
        style.rules
    in
    ignore (reorder registry ~on_existing ~on_insert modules)
end

module Style_spec = Style_spec
