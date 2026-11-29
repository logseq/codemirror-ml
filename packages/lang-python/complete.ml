(* Adapted from @codemirror/lang-python 6.2.1, src/complete.ts, at
   b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   SPDX-License-Identifier: MIT *)

open Codemirror_ml_autocomplete
open Codemirror_ml_state
open Lezer_common
module Language = Codemirror_ml_language.Language
module Node = Syntax_node
module Cursor = Tree_cursor

type definition = { label : Completion.text; kind : Completion.text }

let utf16 text = Utf16.of_utf8 text |> Utf16.to_code_units
let variable = utf16 "variable"
let function_ = utf16 "function"
let class_ = utf16 "class"
let namespace = utf16 "namespace"

let scope_node = function
  | "Script" | "Body" | "FunctionDefinition" | "ClassDefinition"
  | "LambdaExpression" | "ForStatement" | "MatchClause" ->
      true
  | _ -> false

let excluded_node = function
  | "String" | "FormatString" | "Comment" | "PropertyName" -> true
  | _ -> false

let variable_name = Node_type.Name "VariableName"

let define_id node define kind outer =
  if outer then false
  else (
    Option.iter (fun child -> define child kind) (Node.get_child node variable_name);
    true)

let rec define_until node ~stop define =
  match node with
  | Some node when not (stop (Node.name node)) ->
      if Node.name node = "VariableName" then define node variable;
      define_until (Node.next_sibling node) ~stop define
  | _ -> ()

let import_definitions node define =
  let kind =
    match Node.first_child node with
    | Some child when Node.name child = "from" -> variable
    | _ -> namespace
  in
  let rec loop = function
    | None -> ()
    | Some child ->
        let next = Node.next_sibling child in
        if
          Node.name child = "VariableName"
          && not (Option.exists (fun node -> Node.name node = "as") next)
        then define child kind;
        loop next
  in
  loop (Node.get_child node (Node_type.Name "import"))

let parameter_definitions node define =
  let rec loop after_operator = function
    | None -> ()
    | Some child ->
        let name = Node.name child in
        if name = "VariableName" && not after_operator then define child variable;
        (* The grammar names of operators containing '*' also include '**'. *)
        loop (name = "AssignOp" || String.contains name '*') (Node.next_sibling child)
  in
  loop false (Node.first_child node)

let gather name cursor define outer =
  match name with
  | "FunctionDefinition" -> define_id (Cursor.node cursor) define function_ outer
  | "ClassDefinition" -> define_id (Cursor.node cursor) define class_ outer
  | "CapturePattern" | "AsPattern" ->
      define_id (Cursor.node cursor) define variable outer
  | "ForStatement" ->
      if outer then
        define_until (Node.first_child (Cursor.node cursor))
          ~stop:(String.equal "in") define;
      false
  | "ImportStatement" ->
      import_definitions (Cursor.node cursor) define;
      false
  | "AssignStatement" ->
      define_until (Node.first_child (Cursor.node cursor))
        ~stop:(function ":" | "AssignOp" -> true | _ -> false) define;
      false
  | "ParamList" ->
      parameter_definitions (Cursor.node cursor) define;
      false
  | _ -> false

let scope_cache = Domain.DLS.new_key Node_weak_map.create
let scope_mode = Tree.mode ~include_anonymous:true ()

let rec get_scope cache doc node =
  match Node_weak_map.get cache node with
  | Some definitions -> definitions
  | None ->
      let definitions = ref [] and top = ref true in
      let define node kind =
        let label =
          Text.slice_string doc ~from:(Node.from node) ~to_:(Node.to_ node) ()
          |> Utf16.to_code_units
        in
        definitions := { label; kind } :: !definitions
      in
      let cursor = Node.cursor ~mode:scope_mode node in
      let enter cursor =
        let name = Cursor.name cursor in
        if name <> "" then
          if gather name cursor define !top || (not !top && scope_node name) then
            false
          else (
            top := false;
            true)
        else if Cursor.to_ cursor - Cursor.from cursor > 8192 then (
          definitions :=
            List.rev_append (get_scope cache doc (Cursor.node cursor)) !definitions;
          false)
        else true
      in
      Cursor.iterate ~enter cursor;
      let definitions = List.rev !definitions in
      Node_weak_map.set cache node definitions;
      definitions

let is_identifier_unit code =
  (0x30 <= code && code <= 0x39)
  || (0x41 <= code && code <= 0x5a)
  || (0x61 <= code && code <= 0x7a)
  || code = 0x5f
  || (0xa1 <= code && code <= 0xffff)

let is_identifier length get =
  let rec loop i = i = length || (is_identifier_unit (get i) && loop (i + 1)) in
  length > 0 && loop 0

let resolve context =
  Tree.resolve_inner ~side:Tree.Left (Language.syntax_tree context.Completion.state)
    context.pos

let make_definition definition =
  Completion.make ~kind:definition.kind definition.label

let local_completion_source =
  {
    Editor.run =
      (fun _host context ->
        let inner = resolve context in
        let name = Node.name inner in
        if excluded_node name then Completion.Immediate None
        else
          let state = context.state in
          let from = Node.from inner and to_ = Node.to_ inner in
          let is_word =
            name = "VariableName"
            || (to_ - from < 20
               && let token = Editor_state.slice_doc state ~from ~to_ () in
                  is_identifier (Utf16.length token) (Utf16.get token))
          in
          if not is_word && context.activation = Completion.Implicit then
            Completion.Immediate None
          else
            let cache = Domain.DLS.get scope_cache in
            let doc = Editor_state.doc state in
            let rec collect reversed node =
              let reversed =
                if scope_node (Node.name node) then
                  List.rev_append (get_scope cache doc node) reversed
                else reversed
              in
              match Node.parent node with
              | Some parent -> collect reversed parent
              | None -> List.rev_map make_definition reversed
            in
            let options = collect [] inner in
            let from = if is_word then from else context.pos in
            let valid_for text ~from:_ ~to_:_ _ =
              is_identifier (Array.length text) (Array.get text)
            in
            Completion.Immediate (Some (Completion.result ~from ~valid_for options)));
  }

let globals =
  [ ("constant",
    [
      "__annotations__"; "__builtins__"; "__debug__"; "__doc__";
      "__import__"; "__name__"; "__loader__"; "__package__"; "__spec__";
      "False"; "None"; "True";
    ]);
    ("type",
    [
      "ArithmeticError"; "AssertionError"; "AttributeError"; "BaseException";
      "BlockingIOError"; "BrokenPipeError"; "BufferError"; "BytesWarning";
      "ChildProcessError"; "ConnectionAbortedError"; "ConnectionError";
      "ConnectionRefusedError"; "ConnectionResetError"; "DeprecationWarning";
      "EOFError"; "Ellipsis"; "EncodingWarning"; "EnvironmentError";
      "Exception"; "FileExistsError"; "FileNotFoundError";
      "FloatingPointError"; "FutureWarning"; "GeneratorExit"; "IOError";
      "ImportError"; "ImportWarning"; "IndentationError"; "IndexError";
      "InterruptedError"; "IsADirectoryError"; "KeyError";
      "KeyboardInterrupt"; "LookupError"; "MemoryError";
      "ModuleNotFoundError"; "NameError"; "NotADirectoryError";
      "NotImplemented"; "NotImplementedError"; "OSError"; "OverflowError";
      "PendingDeprecationWarning"; "PermissionError"; "ProcessLookupError";
      "RecursionError"; "ReferenceError"; "ResourceWarning"; "RuntimeError";
      "RuntimeWarning"; "StopAsyncIteration"; "StopIteration"; "SyntaxError";
      "SyntaxWarning"; "SystemError"; "SystemExit"; "TabError";
      "TimeoutError"; "TypeError"; "UnboundLocalError"; "UnicodeDecodeError";
      "UnicodeEncodeError"; "UnicodeError"; "UnicodeTranslateError";
      "UnicodeWarning"; "UserWarning"; "ValueError"; "Warning";
      "ZeroDivisionError";
    ]);
    ("class",
    [
      "bool"; "bytearray"; "bytes"; "classmethod"; "complex"; "float";
      "frozenset"; "int"; "list"; "map"; "memoryview"; "object"; "range";
      "set"; "staticmethod"; "str"; "super"; "tuple"; "type";
    ]);
    ("function",
    [
      "abs"; "aiter"; "all"; "anext"; "any"; "ascii"; "bin"; "breakpoint";
      "callable"; "chr"; "compile"; "delattr"; "dict"; "dir"; "divmod";
      "enumerate"; "eval"; "exec"; "exit"; "filter"; "format"; "getattr";
      "globals"; "hasattr"; "hash"; "help"; "hex"; "id"; "input";
      "isinstance"; "issubclass"; "iter"; "len"; "license"; "locals"; "max";
      "min"; "next"; "oct"; "open"; "ord"; "pow"; "print"; "property";
      "quit"; "repr"; "reversed"; "round"; "setattr"; "slice"; "sorted";
      "sum"; "vars"; "zip";
    ]);
  ]
  |> List.concat_map (fun (kind, names) ->
         let kind = utf16 kind in
         List.map (fun label -> { label = utf16 label; kind }) names)

let snippets =
  [
    ("def", "function", "def ${name}(${params}):\n\t${}");
    ("for", "loop", "for ${name} in ${collection}:\n\t${}");
    ("while", "loop", "while ${}:\n\t${}");
    ("try", "/ except block", "try:\n\t${}\nexcept ${error}:\n\t${}");
    ("if", "block", "if ${}:\n\t\n");
    ("if", "/ else block", "if ${}:\n\t${}\nelse:\n\t${}");
    ( "class",
      "definition",
      "class ${name}:\n\tdef __init__(self, ${params}):\n\t\t\t${}" );
    ("import", "statement", "import ${module}");
    ("from", "import", "from ${module} import ${names}");
  ]
  |> List.map (fun (label, detail, template) ->
         (utf16 label, utf16 detail, Snippet.parse (utf16 template)))

let global_completion =
  {
    Editor.run =
      (fun host ->
        let keyword = utf16 "keyword" in
        let options =
          List.map make_definition globals
          @ List.map
              (fun (label, detail, template) ->
                Editor.snippet_completion host template
                  (Completion.make ~detail ~kind:keyword label))
              snippets
        in
        let source = Editor.complete_from_list options in
        let rec allowed node =
          not (excluded_node (Node.name node))
          && (Node_type.is_top (Node.node_type node)
             || Option.fold ~none:true ~some:allowed (Node.parent node))
        in
        fun context ->
          if allowed (resolve context) then source context
          else Completion.Immediate None);
  }
