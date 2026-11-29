(* Adapted from @codemirror/lang-go 6.0.1, src/complete.ts, at
   b6aa0b765989c9bc0924def77fdef2f25be5ca70. See LICENSE. *)

open Codemirror_ml_state
open Codemirror_ml_autocomplete
open Lezer_common
module Language = Codemirror_ml_language.Language

type completion_view = {
  apply_snippet :
    Snippet.template ->
    (completion_view, unit) Completion.t ->
    from:int -> to_:int -> unit;
}

type completion_source =
  (Editor_state.t, completion_view, unit, Change_desc.t) Completion.source

let completion_sources : completion_source Language.Data.key = Language.Data.key ()

let cache = Domain.DLS.new_key (fun () -> Node_weak_map.create ())
let include_anonymous = Tree.mode ~include_anonymous:true ()

let scope = function
  | "SourceFile" | "Block" | "FunctionDecl" | "MethodDecl" | "FunctionLiteral"
  | "ForStatement" | "SwitchStatement" | "TypeSwitchStatement" | "IfStatement" ->
      true
  | _ -> false

let definitions =
  let units kind = Utf16.of_utf8 kind |> Utf16.to_code_units in
  let function_kind = Some (units "function", None)
  and variable = Some (units "var", Some "VarSpec")
  and constant = Some (units "constant", Some "ConstSpec")
  and type_kind = Some (units "type", Some "TypeSpec")
  and import = Some (units "constant", Some "ImportSpec")
  and parameter = Some (units "var", None) in
  function
  | "FunctionDecl" -> function_kind
  | "VarDecl" -> variable
  | "ConstDecl" -> constant
  | "TypeDecl" -> type_kind
  | "ImportDecl" -> import
  | "Parameter" -> parameter
  | _ -> None

let gather_definitions node kind spec define =
  let rec gather = function
    | None -> ()
    | Some node ->
        let name = Syntax_node.name node in
        if name = "SpecList" || Option.exists (String.equal name) spec then
          gather (Syntax_node.first_child node)
        else if name = "DefName" then define node kind;
        gather (Syntax_node.next_sibling node)
  in
  gather (Syntax_node.first_child node)

let rec get_scope cache doc node =
  match Node_weak_map.get cache node with
  | Some cached -> cached
  | None ->
      let options = ref [] and top = ref true in
      let define node kind =
        let label =
          Text.slice_string doc ~from:(Syntax_node.from node) ~to_:(Syntax_node.to_ node) ()
          |> Utf16.to_code_units
        in
        options := Completion.make ~kind label :: !options
      in
      Syntax_node.cursor ~mode:include_anonymous node
      |> Tree_cursor.iterate ~enter:(fun cursor ->
          if !top then (
            top := false;
            true)
          else
            match Tree_cursor.name cursor with
            | "" when Tree_cursor.to_ cursor - Tree_cursor.from cursor > 8192 ->
                (* Reuse completions in large internal nodes across parser edits. *)
                let nested = get_scope cache doc (Tree_cursor.node cursor) in
                options := List.rev_append nested !options;
                false
            | name ->
                match definitions name with
                | Some (kind, spec) ->
                    gather_definitions (Tree_cursor.node cursor) kind spec define;
                    false
                | None -> not (scope name));
      let result = List.rev !options in
      Node_weak_map.set cache node result;
      result

let suppressed node =
  match Syntax_node.name node with
  | "String" | "LineComment" | "BlockComment" | "DefName" | "LabelName"
  | "FieldName" | "." | "?." -> true
  | _ -> false

let resolved_node state pos = Tree.resolve_inner ~side:Left (Language.syntax_tree state) pos

let identifier_unit code =
  (0x30 <= code && code <= 0x39)
  || (0x41 <= code && code <= 0x5A)
  || (0x61 <= code && code <= 0x7A)
  || code = 0x5F || code = 0x24 || (0xA1 <= code && code <= 0xFFFF)

let identifier ~length get =
  let rec loop index =
    index = length || (identifier_unit (get index) && loop (index + 1))
  in
  length > 0 && loop 0

let local_completion_source : completion_source =
 fun context ->
  let { Completion.state; pos; activation; _ } = context in
  let inner = resolved_node state pos in
  Completion.Immediate
    (if suppressed inner then None
     else
       let from = Syntax_node.from inner and to_ = Syntax_node.to_ inner in
       let is_word =
         Syntax_node.name inner = "VariableName"
         || (to_ - from < 20
            && let text = Editor_state.slice_doc state ~from ~to_ () in
               identifier ~length:(Utf16.length text) (Utf16.get text))
       in
       if not is_word && activation = Completion.Implicit then None
       else
         let doc = Editor_state.doc state and cache = Domain.DLS.get cache in
         let rec collect node options =
           let options =
             if scope (Syntax_node.name node) then
               List.rev_append (get_scope cache doc node) options
             else options
           in
           match Syntax_node.parent node with
           | Some parent -> collect parent options
           | None -> List.rev options
         in
         let valid_for text ~from:_ ~to_:_ _ =
           identifier ~length:(Array.length text) (Array.get text)
         in
         Some (Completion.result ~from:(if is_word then from else pos) ~valid_for (collect inner [])))
