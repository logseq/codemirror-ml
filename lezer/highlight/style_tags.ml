(* Adapted from Lezer Highlight, highlight.ts at 411321ba. See LICENSE. *)
open Lezer_common

type style = { tags : Tag.t list; opaque : bool; inherit_ : bool }
type error = Invalid_path of string | Invalid_json_string of string
type mode = Opaque | Inherit | Normal

type rule = {
  style : style option;
  mode : mode;
  parents : string list;
  depth : int;
}

let make_rule tags mode parents =
  (* Share the boxed match result across all nodes that match this rule. *)
  let style =
    Some { tags; opaque = mode = Opaque; inherit_ = mode = Inherit }
  in
  { style; mode; parents; depth = List.length parents }

let combine old fresh =
  let rec merge acc old fresh =
    match (old, fresh) with
    | [], [] -> List.rev acc
    | left :: rest, [] -> take acc left rest []
    | left :: rest, right :: _ when left.depth > right.depth ->
        take acc left rest fresh
    | _, right :: rest -> take acc right old rest
  and take acc rule old fresh =
    match acc with
    | prev :: _ when rule.depth = 0 && prev.depth = 0 && rule.mode = prev.mode
      ->
        merge acc old fresh
    | _ -> merge (rule :: acc) old fresh
  in
  merge [] old fresh

let rule_prop = Node_prop.create ~combine ()

exception Selector_error of error

let byte s i = Char.code s.[i]
let high_surrogate code = code >= 0xd800 && code <= 0xdbff
let low_surrogate code = code >= 0xdc00 && code <= 0xdfff

let add_wtf8 out code =
  let add code = Buffer.add_char out (Char.chr code) in
  let continuation shift = add (0x80 lor ((code lsr shift) land 0x3f)) in
  if code < 0x80 then add code
  else if code < 0x800 then (
    add (0xc0 lor (code lsr 6));
    continuation 0)
  else if code < 0x10000 then (
    add (0xe0 lor (code lsr 12));
    continuation 6;
    continuation 0)
  else (
    add (0xf0 lor (code lsr 18));
    continuation 12;
    continuation 6;
    continuation 0)

let hex_value = function
  | '0' .. '9' as c -> Char.code c - Char.code '0'
  | 'a' .. 'f' as c -> Char.code c - Char.code 'a' + 10
  | 'A' .. 'F' as c -> Char.code c - Char.code 'A' + 10
  | _ -> -1

let decode_json_string part start stop =
  let invalid () =
    raise
      (Selector_error
         (Invalid_json_string (String.sub part start (stop - start))))
  in
  let last = stop - 1 in
  if last <= start || part.[last] <> '"' then invalid ();
  let out = Buffer.create (last - start - 1) in
  let flush pending = if pending >= 0 then add_wtf8 out pending in
  let read_hex i =
    if i + 4 > last then invalid ();
    let a = hex_value part.[i] in
    let b = hex_value part.[i + 1] in
    let c = hex_value part.[i + 2] in
    let d = hex_value part.[i + 3] in
    if a lor b lor c lor d < 0 then invalid ();
    (a lsl 12) lor (b lsl 8) lor (c lsl 4) lor d
  in
  let rec read i pending =
    if i = last then flush pending
    else
      match part.[i] with
      | '"' | '\000' .. '\031' -> invalid ()
      | '\\' -> (
          if i + 1 >= last then invalid ();
          match part.[i + 1] with
          | ('"' | '\\' | '/') as c -> push (i + 2) pending (Char.code c)
          | 'b' -> push (i + 2) pending 8
          | 'f' -> push (i + 2) pending 12
          | 'n' -> push (i + 2) pending 10
          | 'r' -> push (i + 2) pending 13
          | 't' -> push (i + 2) pending 9
          | 'u' -> push (i + 6) pending (read_hex (i + 2))
          | _ -> invalid ())
      | '\237'
        when i + 2 < last
             && byte part (i + 1) land 0xe0 = 0xa0
             && byte part (i + 2) land 0xc0 = 0x80 ->
          (* Combine a raw WTF-8 surrogate with an adjacent escaped unit too. *)
          let code =
            0xd000
            lor ((byte part (i + 1) land 0x3f) lsl 6)
            lor (byte part (i + 2) land 0x3f)
          in
          push (i + 3) pending code
      | c ->
          flush pending;
          Buffer.add_char out c;
          read (i + 1) (-1)
  and push i pending code =
    if pending >= 0 && low_surrogate code then (
      add_wtf8 out (0x10000 + ((pending - 0xd800) lsl 10) + (code - 0xdc00));
      read i (-1))
    else (
      flush pending;
      if high_surrogate code then read i code
      else (
        add_wtf8 out code;
        read i (-1)))
  in
  read (start + 1) (-1);
  Buffer.contents out

let quoted_end part pos length =
  let line_terminator i =
    match part.[i] with
    | '\n' | '\r' -> true
    | '\226' ->
        i + 2 < length
        && part.[i + 1] = '\128'
        && (part.[i + 2] = '\168' || part.[i + 2] = '\169')
    | _ -> false
  in
  let rec scan i =
    if i >= length then -1
    else
      match part.[i] with
      | '"' -> i + 1
      | '\\' ->
          if i + 1 = length || line_terminator (i + 1) then -1 else scan (i + 2)
      | _ -> scan (i + 1)
  in
  if pos < length && part.[pos] = '"' then scan (pos + 1) else -1

let separator = function '/' | '!' -> true | _ -> false

let utf16_length part start stop =
  let rec count i units =
    if i = stop then units
    else
      let c = byte part i in
      let n = if c < 0x80 || c >= 0xc0 then 1 else 0 in
      count (i + 1) (units + n + if c >= 0xf0 then 1 else 0)
  in
  count start 0

let parse_path tags part =
  let length = String.length part in
  let invalid () = raise (Selector_error (Invalid_path part)) in
  let rec skip_separators i =
    if i < length && separator part.[i] then skip_separators (i + 1) else i
  in
  let rec skip_name i =
    if i < length && not (separator part.[i]) then skip_name (i + 1) else i
  in
  let finish mode = function
    | name :: parents when name <> "" -> (name, make_rule tags mode parents)
    | _ -> invalid ()
  in
  let rec parse pos pieces =
    if
      pos > 0
      && length - pos = 3
      && part.[pos] = '.'
      && part.[pos + 1] = '.'
      && part.[pos + 2] = '.'
    then finish Inherit pieces
    else
      let quoted = quoted_end part pos length in
      let start, stop =
        if quoted >= 0 then (pos, quoted)
        else
          let start = skip_separators pos in
          if start = length then invalid ();
          (start, skip_name start)
      in
      let name =
        match part.[start] with
        | '*' when stop = start + 1 -> ""
        | '"' -> decode_json_string part start stop
        | _ -> String.sub part start (stop - start)
      in
      (* Only the quoted alternative in the upstream regexp is anchored.
         Upstream advances by the match length, ignoring its starting index.
         For a later match, only offsets within the ASCII separator run can
         reach the next delimiter. Its length is measured in UTF-16 units. *)
      let next =
        if start = pos then stop
        else
          let units = utf16_length part start stop in
          if units >= start - pos then invalid ();
          pos + units
      in
      let pieces = name :: pieces in
      if next = length then finish Normal pieces
      else if part.[next] = '!' && next + 1 = length then finish Opaque pieces
      else if part.[next] = '/' then parse (next + 1) pieces
      else invalid ()
  in
  parse 0 []

let array_index key =
  let length = String.length key in
  if
    length = 0 || length > 10
    || (length > 1 && key.[0] = '0')
    || not (String.for_all (function '0' .. '9' -> true | _ -> false) key)
  then None
  else
    let index = Int64.of_string key in
    if Int64.compare index 4294967295L < 0 then Some index else None

let object_entries selectors =
  let values = Hashtbl.create (List.length selectors) in
  let keys =
    List.filter_map
      (fun (key, value) ->
        let first = not (Hashtbl.mem values key) in
        Hashtbl.replace values key value;
        if first then Some (key, array_index key) else None)
      selectors
  in
  let compare (_, left) (_, right) =
    match (left, right) with
    | Some left, Some right -> Int64.compare left right
    | Some _, None -> -1
    | None, Some _ -> 1
    | None, None -> 0
  in
  List.map
    (fun (key, _) -> (key, Hashtbl.find values key))
    (List.stable_sort compare keys)

let style_tags selectors =
  try
    let by_name = Hashtbl.create (List.length selectors) in
    let names = ref [] in
    List.iter
      (fun (selector, tags) ->
        List.iter
          (fun part ->
            if part <> "" then
              let name, rule = parse_path tags part in
              match Hashtbl.find_opt by_name name with
              | Some rules -> Hashtbl.replace by_name name (rule :: rules)
              | None ->
                  names := name :: !names;
                  Hashtbl.add by_name name [ rule ])
          (String.split_on_char ' ' selector))
      (object_entries selectors);
    let compare_depth left right = Int.compare right.depth left.depth in
    let rules =
      List.rev_map
        (fun name ->
          let rules = List.rev (Hashtbl.find by_name name) in
          (name, List.stable_sort compare_depth rules))
        !names
    in
    Ok (Node_prop.add rule_prop (Node_type.match_ rules))
  with Selector_error error -> Error error

let rec match_rule match_context node = function
  | [] -> None
  | rule :: rest ->
      if rule.depth = 0 || match_context node rule.parents then rule.style
      else match_rule match_context node rest

let get_style_tags node =
  let rules =
    Node_type.prop_or (Syntax_node.node_type node) rule_prop ~default:[]
  in
  match_rule Syntax_node.match_context_reversed node rules

let get_cursor_style_tags cursor =
  let rules =
    Node_type.prop_or (Tree_cursor.node_type cursor) rule_prop ~default:[]
  in
  match_rule Tree_cursor.match_context_reversed cursor rules
