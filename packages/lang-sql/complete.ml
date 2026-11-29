(* Port of @codemirror/lang-sql src/complete.ts at 62abf00f18da6146b8de63f654a48b0faabd9f7a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_autocomplete
module Editor = Codemirror_ml_autocomplete.Editor
open Codemirror_ml_state
open Lezer_common
module Units = Input.Text

type candidate = {
  build : 'view 'node. ('view, 'node) Editor.host -> ('view, 'node) Completion.t;
}

type column = Column of string | Option of candidate

type namespace =
  | Columns of column list
  | Namespaces of (string * namespace) list
  | Self of candidate * namespace

type keyword_kind = Keyword | Type | Variable

let text value = Units.of_wtf8 value |> Units.to_code_units
let label_key units = Units.of_code_units units |> Units.to_wtf8
let code = Stdlib.Char.code
let opening_quote = function 96 | 39 | 34 | 91 -> true | _ -> false
let closing_quote = function 96 | 39 | 34 | 93 -> true | _ -> false
let close_for quote = if quote = code '[' then code ']' else quote
let lower ch = ch >= code 'a' && ch <= code 'z'
let upper ch = ch >= code 'A' && ch <= code 'Z'
let digit ch = ch >= code '0' && ch <= code '9'
let word ch = lower ch || upper ch || digit ch || ch = code '_'

let slice doc node =
  Text.slice_string doc ~from:(Syntax_node.from node)
    ~to_:(Syntax_node.to_ node) ()

let id_name doc node =
  let str = slice doc node in
  let len = Units.length str in
  let rec single_line i =
    if i >= len - 1 then true
    else
      match Units.get str i with
      | 10 | 13 | 0x2028 | 0x2029 -> false
      | _ -> single_line (i + 1)
  in
  if
    len >= 2
    && opening_quote (Units.get str 0)
    && closing_quote (Units.get str (len - 1))
    && single_line 1
  then Utf16.sub str 1 (len - 2) |> Units.to_wtf8
  else Units.to_wtf8 str

let plain_id node =
  match Syntax_node.name node with
  | "Identifier" | "QuotedIdentifier" -> true
  | _ -> false

let contains_comment name =
  let rec scan i j =
    if j = 7 then true
    else if i + j >= String.length name then false
    else if name.[i + j] = "Comment".[j] then scan i (j + 1)
    else scan (i + 1) 0
  in
  scan 0 0

let token_before node =
  let cursor = Syntax_node.cursor node in
  let rec move from =
    Tree_cursor.move_to ~side:Left cursor from;
    if contains_comment (Tree_cursor.name cursor) then
      move (Tree_cursor.from cursor)
    else Tree_cursor.node cursor
  in
  move (Syntax_node.from node)

let path_for doc id =
  if Syntax_node.name id <> "CompositeIdentifier" then [ id_name doc id ]
  else
    let rec collect names = function
      | None -> List.rev names
      | Some node ->
          let names =
            if plain_id node then id_name doc node :: names else names
          in
          collect names (Syntax_node.next_sibling node)
    in
    collect [] (Syntax_node.first_child id)

let parents_for doc node =
  let rec collect path node =
    if Syntax_node.name node <> "." then path
    else
      let id = token_before node in
      if plain_id id then collect (id_name doc id :: path) (token_before id)
      else path
  in
  collect [] node

let end_from = function
  | "where" | "group" | "having" | "order" | "union" | "intersect" | "except"
  | "all" | "distinct" | "limit" | "offset" | "fetch" | "for" ->
      true
  | _ -> false

type aliases = {
  paths : (string, string list) Hashtbl.t;
  mutable names_rev : string list;
}

let get_aliases doc at =
  let rec statement current =
    if Syntax_node.name current = "Statement" then Some current
    else Option.bind (Syntax_node.parent current) statement
  in
  let rec scan saw_from previous aliases = function
    | None -> aliases
    | Some node ->
        let name = Syntax_node.name node in
        let kw =
          if name = "Keyword" then
            slice doc node |> Units.to_wtf8 |> String.lowercase_ascii
          else ""
        in
        if saw_from && end_from kw then aliases
        else
          let next = Syntax_node.next_sibling node in
          let aliases =
            match previous with
            | Some id when saw_from -> (
                let alias =
                  if kw = "as" then
                    match next with
                    | Some node when plain_id node -> next
                    | _ -> None
                  else if plain_id node then Some node
                  else None
                in
                match Option.map (id_name doc) alias with
                | None | Some "" -> aliases
                | Some name ->
                    let aliases =
                      match aliases with
                      | Some aliases -> aliases
                      | None -> { paths = Hashtbl.create 8; names_rev = [] }
                    in
                    if not (Hashtbl.mem aliases.paths name) then
                      aliases.names_rev <- name :: aliases.names_rev;
                    Hashtbl.replace aliases.paths name (path_for doc id);
                    Some aliases)
            | _ -> aliases
          in
          let previous =
            if String.ends_with ~suffix:"Identifier" name then Some node
            else None
          in
          scan (saw_from || kw = "from") previous aliases next
  in
  Option.bind (statement at) (fun node ->
      scan false None None (Syntax_node.first_child node))

type source_context = {
  from : int;
  quoted : int option;
  parents : string list;
  empty : bool;
  aliases : aliases option;
}

let source_context state start_pos =
  let doc = Editor_state.doc state in
  let node =
    Tree.resolve_inner ~side:Left
      (Codemirror_ml_language.Language.syntax_tree state)
      start_pos
  in
  let aliases = get_aliases doc node in
  let name = Syntax_node.name node in
  if plain_id node || name = "Keyword" then
    let from = Syntax_node.from node in
    let quoted =
      if name = "QuotedIdentifier" then
        Some (Units.get (Text.slice_string doc ~from ~to_:(from + 1) ()) 0)
      else None
    in
    {
      from;
      quoted;
      parents = parents_for doc (token_before node);
      empty = false;
      aliases;
    }
  else if name = "." then
    {
      from = start_pos;
      quoted = None;
      parents = parents_for doc node;
      empty = false;
      aliases;
    }
  else { from = start_pos; quoted = None; parents = []; empty = true; aliases }

let wrap_label opening closing label =
  Array.concat [ [| opening |]; label; [| closing |] ]

let quote_options opening closing =
  List.map (fun option ->
      let label = option.Completion.label in
      let label =
        if Array.length label > 0 && label.(0) = opening then label
        else wrap_label opening closing label
      in
      { option with Completion.label; apply = Default_label })

let span units ~from:_ ~to_:_ _ = Array.for_all word units

let quoted_span units ~from:_ ~to_:_ _ =
  let len = Array.length units in
  let start = if len > 0 && opening_quote units.(0) then 1 else 0 in
  let stop =
    if len > start && closing_quote units.(len - 1) then len - 1 else len
  in
  let rec loop i = i >= stop || (word units.(i) && loop (i + 1)) in
  loop start

let name_completion ~quote ~insensitive name kind =
  let label = text name in
  let start ch = lower ch || ch = code '_' || (insensitive && upper ch) in
  let rec is_identifier i =
    i = Array.length label
    || ((start label.(i) || digit label.(i)) && is_identifier (i + 1))
  in
  let apply =
    if Array.length label > 0 && start label.(0) && is_identifier 1 then
      Completion.Default_label
    else Insert_text (wrap_label quote (close_for quote) label)
  in
  Completion.make ~kind:(text kind) ~apply label

let path_parts name =
  let length = String.length name in
  let part = Buffer.create length in
  let flush parts =
    let segment = Buffer.contents part in
    Buffer.clear part;
    segment :: parts
  in
  let rec split i parts =
    if i >= length then List.rev (flush parts)
    else
      match name.[i] with
      | '\\' when i + 1 < length && name.[i + 1] = '.' ->
          Buffer.add_char part '.';
          split (i + 2) parts
      | '.' | '\000' -> split (i + 1) (flush parts)
      | ch ->
          Buffer.add_char part ch;
          split (i + 1) parts
  in
  split 0 []

type ('view, 'node) level_builder = {
  children : (string, ('view, 'node) level_builder) Hashtbl.t;
  by_label : (string, ('view, 'node) Completion.t) Hashtbl.t;
  mutable order_rev : string list;
}

type ('view, 'node) level = {
  children : (string, ('view, 'node) level) Hashtbl.t;
  options : ('view, 'node) Completion.t list;
}

let entries level = List.rev_map (Hashtbl.find level.by_label) level.order_rev

let rec freeze (level : (_, _) level_builder) =
  let children = Hashtbl.create (Hashtbl.length level.children) in
  Hashtbl.iter
    (fun name child -> Hashtbl.add children name (freeze child))
    level.children;
  { children; options = entries level }

let create_builder () =
  { children = Hashtbl.create 8; by_label = Hashtbl.create 8; order_rev = [] }

let add_completion level completion =
  let name = label_key completion.Completion.label in
  if not (Hashtbl.mem level.by_label name) then
    level.order_rev <- name :: level.order_rev;
  Hashtbl.replace level.by_label name completion

let make_levels host namespace tables schemas default_table default_schema spec
    =
  let quotes = Units.of_wtf8 spec.Tokens.identifier_quotes in
  let quote =
    if Units.length quotes = 0 then code '"' else Units.get quotes 0
  in
  let completion =
    name_completion ~quote ~insensitive:spec.case_insensitive_identifiers
  in
  let child (level : (_, _) level_builder) name =
    match Hashtbl.find_opt level.children name with
    | Some child -> child
    | None ->
        let child = create_builder () in
        if name <> "" && not (Hashtbl.mem level.by_label name) then
          add_completion level (completion name "type");
        Hashtbl.add level.children name child;
        child
  in
  let rec add_namespace level = function
    | Columns options ->
        List.iter
          (function
            | Column name -> add_completion level (completion name "property")
            | Option option -> add_completion level (option.build host))
          options
    | Self (_, namespace) -> add_namespace level namespace
    | Namespaces named ->
        List.iter
          (fun (name, namespace) ->
            let self, namespace =
              match namespace with
              | Self (self, namespace) -> (Some self, namespace)
              | _ -> (None, namespace)
            in
            let rec descend level = function
              | [] -> level
              | [ name ] ->
                  Option.iter
                    (fun self -> add_completion level (self.build host))
                    self;
                  child level name
              | name :: rest -> descend (child level name) rest
            in
            add_namespace (descend level (path_parts name)) namespace)
          (Object_keys.in_property_order named)
  in
  let top = create_builder () in
  let schema_level = Option.map (child top) default_schema in
  let tables_level = Option.value schema_level ~default:top in
  add_namespace top namespace;
  List.iter
    (fun option -> add_completion tables_level (option.build host))
    tables;
  List.iter (fun option -> add_completion top (option.build host)) schemas;
  Option.iter
    (fun level -> List.iter (add_completion top) (entries level))
    schema_level;
  Option.iter
    (fun name ->
      List.iter (add_completion top) (entries (child tables_level name)))
    default_table;
  freeze top

let quote_after state pos closing =
  let unit = Editor_state.slice_doc state ~from:pos ~to_:(pos + 1) () in
  Units.length unit = 1 && Units.get unit 0 = closing

let complete_from_schema namespace ~tables ~schemas ~default_table
    ~default_schema spec =
  let nonempty = function Some "" -> None | other -> other in
  let default_table = nonempty default_table
  and default_schema = nonempty default_schema in
  {
    Editor.run =
      (fun host ->
        let top =
          make_levels host namespace tables schemas default_table default_schema
            spec
        in
        let child level = Hashtbl.find_opt level.children in
        let default_schema = Option.bind default_schema (child top) in
        let default_table =
          Option.bind default_schema (fun schema ->
              Option.bind default_table (child schema))
        in
        let rec descend level name =
          match child level name with
          | Some _ as child -> child
          | None -> (
              match default_schema with
              | Some schema when level == top -> descend schema name
              | Some schema when level == schema ->
                  Option.bind default_table (fun table -> child table name)
              | _ -> None)
        in
        fun context ->
          let { from; quoted; parents; empty; aliases } =
            source_context context.state context.pos
          in
          if empty && context.activation <> Explicit then
            Completion.Immediate None
          else
            let parents =
              match (aliases, parents) with
              | Some aliases, [ name ] ->
                  Option.value
                    (Hashtbl.find_opt aliases.paths name)
                    ~default:parents
              | _ -> parents
            in
            let level =
              List.fold_left
                (fun level name ->
                  Option.bind level (fun level -> descend level name))
                (Some top) parents
            in
            Completion.Immediate
              (Option.map
                 (fun level ->
                   let options =
                     match aliases with
                     | Some aliases when level == top ->
                         let ordered =
                           List.rev_map
                             (fun name -> (name, ()))
                             aliases.names_rev
                           |> Object_keys.in_property_order
                         in
                         level.options
                         @ List.map
                             (fun (name, ()) ->
                               Completion.make ~kind:(text "constant")
                                 (text name))
                             ordered
                     | _ -> level.options
                   in
                   match quoted with
                   | None -> Completion.result ~from ~valid_for:span options
                   | Some opening ->
                       let closing = close_for opening in
                       let to_ =
                         if quote_after context.state context.pos closing then
                           Some (context.pos + 1)
                         else None
                       in
                       Completion.result ~from ?to_ ~valid_for:quoted_span
                         (quote_options opening closing options))
                 level));
  }

let complete_keywords dialect ~upper_case build =
  let open Parser_data.Terms in
  let options =
    Tokens.words dialect
    |> List.map (fun (name, term) ->
        let kind =
          if term = t_Type then Type
          else if term = t_Keyword then Keyword
          else Variable
        in
        let label = if upper_case then Keyword_case.uppercase name else name in
        build ~label ~kind)
  in
  {
    Editor.run =
      (fun host ->
        let source =
          Editor.complete_from_list
            (List.map (fun option -> option.build host) options)
        in
        let rec permitted node =
          match Syntax_node.name node with
          | "QuotedIdentifier" | "String" | "LineComment" | "BlockComment" | "."
            ->
              false
          | _ ->
              Node_type.is_top (Syntax_node.node_type node)
              || Option.fold ~none:true ~some:permitted
                   (Syntax_node.parent node)
        in
        fun context ->
          let node =
            Tree.resolve_inner ~side:Left
              (Codemirror_ml_language.Language.syntax_tree context.state)
              context.pos
          in
          if permitted node then source context else Completion.Immediate None);
  }
