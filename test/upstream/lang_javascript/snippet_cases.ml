(* Supplemental checks for @codemirror/lang-javascript 6.2.5 (a202a000).
   The upstream package registers indentation and syntax cases separately. *)

module Js = Codemirror_ml_lang_javascript
module Auto = Codemirror_ml_autocomplete
module Completion = Auto.Completion
module Snippet = Auto.Snippet
module Utf16 = Codemirror_ml_state.Utf16
module State = Codemirror_ml_state.Editor_state

let units s = Utf16.of_utf8 s |> Utf16.to_code_units
let read text = Utf16.of_code_units text |> Utf16.to_utf8

let require expected actual message = if expected <> actual then failwith message

let published_snippets () =
  let applied = ref None in
  let host =
    {
      Auto.Editor.apply_snippet =
        (fun template target completion ~from ~to_ ->
          let snippet =
            Snippet.instantiate template ~at:from ~line_text:(units target)
              ~indent_unit:(units "  ")
          in
          applied := Some (snippet, read completion.Completion.label, to_));
    }
  in
  let options typescript = Js.Snippets.completions host ~typescript in
  let scripts =
    List.filter_map
      (fun { Completion.label; detail; _ } ->
        Option.map (fun detail -> (read label, read detail)) detail)
  in
  let js =
    [
      ("function", "definition");
      ("for", "loop");
      ("for", "of loop");
      ("do", "loop");
      ("while", "loop");
      ("try", "/ catch block");
      ("if", "block");
      ("if", "/ else block");
      ("class", "definition");
      ("import", "named");
      ("import", "default");
    ]
  in
  let ts = js @ [ ("interface", "definition"); ("type", "definition"); ("enum", "definition") ] in
  let js_options = options false and ts_options = options true in
  require js (scripts js_options) "JavaScript snippet order or metadata";
  require ts (scripts ts_options) "TypeScript snippet order or metadata";
  let words options =
    List.filter_map
      (fun { Completion.label; detail; kind; _ } ->
        require (Some "keyword") (Option.map read kind) "Completion kind";
        if Option.is_none detail then Some (read label) else None)
      options
  in
  let js_words =
    String.split_on_char ' '
      "break case const continue default delete export extends false finally in instanceof let new return static super switch this throw true typeof var yield"
  in
  require js_words (words js_options) "JavaScript keyword order";
  require (js_words @ [ "declare"; "implements"; "private"; "protected"; "public" ])
    (words ts_options) "TypeScript keyword order";
  let for_loop = List.nth js_options 1 in
  (match for_loop.apply with
  | Completion.Custom apply -> apply "  for" for_loop ~from:2 ~to_:5
  | _ -> failwith "Expected a snippet application");
  match !applied with
  | None -> failwith "Host did not receive the snippet"
  | Some (snippet, label, to_) ->
      require ("for", 5) (label, to_) "Completion and range passed to host";
      require [ "for (let index = 0; index < bound; index++) {"; "    "; "  }" ]
        (List.map read snippet.lines) "Snippet insertion";
      require
        [ (0, 11, 16); (0, 22, 27); (1, 30, 35); (0, 37, 42); (2, 52, 52) ]
        (List.map (fun { Snippet.field; from; to_ } -> (field, from, to_)) snippet.ranges)
        "Linked tabstop order and UTF-16 ranges"

module Scope = struct
  type t = Root | Prototype | Callable | Value

  let equal = ( = )
  let hash = Hashtbl.hash

  let own_property_names = function
    | Root ->
        List.map Utf16.of_utf8 [ "Array"; "call"; "count"; "bad name"; "broken"; "1invalid" ]
    | Prototype -> List.map Utf16.of_utf8 [ "call"; "toString"; "broken"; "x_2" ]
    | Callable | Value -> []

  let prototype = function Root -> Some Prototype | _ -> None

  let read _scope name =
    match Utf16.to_utf8 name with
    | "Array" | "call" | "toString" -> Callable
    | "broken" -> failwith "A throwing getter"
    | _ -> Value

  let is_function = function Callable -> true | _ -> false
  let is_truthy _ = true
end

module Scope_completion = Js.Complete.Scope_completion (Scope)

let scope_properties () =
  let source = Scope_completion.source Scope.Root in
  let host =
    { Auto.Editor.apply_snippet = (fun _ _ _ ~from:_ ~to_:_ -> failwith "Unexpected snippet") }
  in
  let context =
    {
      Completion.state = State.create ();
      pos = 0;
      activation = Completion.Explicit;
      view = None;
      aborted = (fun () -> false);
      on_abort = (fun ~on_doc_change:_ _ -> ());
    }
  in
  let run = source.run host in
  (match run { context with activation = Completion.Implicit } with
  | Completion.Immediate None -> ()
  | _ -> failwith "Empty implicit completion should return no result");
  match run context with
  | Completion.Immediate (Some result) ->
      require 0 result.from "Completion starts at the query position";
      require
        [
          ("Array", Some "class", Some 0.);
          ("call", Some "function", Some 0.);
          ("count", Some "variable", Some 0.);
          ("toString", Some "function", Some (-1.));
          ("x_2", Some "variable", Some (-1.));
        ]
        (List.map
           (fun { Completion.label; kind; boost; _ } -> (read label, Option.map read kind, boost))
           result.options)
        "Scope property labels, classification, shadowing, and prototype depth"
  | _ -> failwith "Expected an immediate scope completion result"

let supplemental_cases =
  [
    ("JavaScript and TypeScript snippet metadata and linked tabstops", published_snippets);
    ("JavaScript scope objects deduplicate inherited properties and skip throwing getters", scope_properties);
  ]

let () =
  List.iter (fun (title, test) ->
      try test () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    supplemental_cases;
  Printf.printf "JavaScript completion supplemental cases passed (%d)\n" (List.length supplemental_cases)
