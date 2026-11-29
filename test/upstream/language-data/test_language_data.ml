open Codemirror_ml_language_data
module Utf16 = Codemirror_unicode.Utf16

module Async = struct
  type 'a state = Waiting of ('a -> unit) list | Done of 'a
  type 'a t = 'a state ref

  let return value = ref (Done value)

  let pending () =
    let promise = ref (Waiting []) in
    let resolve value =
      match !promise with
      | Done _ -> failwith "Resolved twice"
      | Waiting observers ->
          promise := Done value;
          List.iter (fun observe -> observe value) (List.rev observers)
    in
    (promise, resolve)

  let map f promise =
    match !promise with
    | Done value -> return (f value)
    | Waiting observers ->
        let mapped, resolve = pending () in
        promise := Waiting ((fun value -> resolve (f value)) :: observers);
        mapped
end

module Catalog = Make (Async)
(* Use the core functor independently to check type interoperability. *)
module D = Codemirror_ml_language.Language_description.Make (Text) (Async)

let text value = Result.get_ok (Utf16.of_utf8 value)
let utf8 value = Result.get_ok (Utf16.to_utf8 value)
let name d = utf8 (D.name d)
let name_of d = Option.map name d
let check label ok = if not ok then failwith label
let eq label expected actual = check label (expected = actual)

let route =
  let simple lang = "lang-" ^ lang ^ ":" ^ lang in
  function
  | Angular -> simple "angular"
  | Cpp -> simple "cpp"
  | Css -> simple "css"
  | Go -> simple "go"
  | Html -> simple "html"
  | Java -> simple "java"
  | Javascript mode ->
      simple "javascript"
      ^ (match mode with
        | Js -> ""
        | Jsx -> ":{jsx:true}"
        | Ts -> ":{typescript:true}"
        | Tsx -> ":{jsx:true,typescript:true}")
  | Jinja -> simple "jinja"
  | Json -> simple "json"
  | Less -> simple "less"
  | Liquid -> simple "liquid"
  | Markdown -> simple "markdown"
  | Php -> simple "php"
  | Python -> simple "python"
  | Rust -> simple "rust"
  | Sass Scss -> simple "sass"
  | Sass Indented -> simple "sass" ^ ":{indented:true}"
  | Sql dialect ->
      simple "sql" ^ ":"
      ^ (match dialect with
        | Cassandra -> "Cassandra"
        | Maria_sql -> "MariaSQL"
        | Ms_sql -> "MSSQL"
        | My_sql -> "MySQL"
        | Plsql -> "PLSQL"
        | Postgre_sql -> "PostgreSQL"
        | Standard_sql -> "StandardSQL"
        | Sqlite -> "SQLite")
  | Vue -> simple "vue"
  | Wast -> simple "wast"
  | Xml -> simple "xml"
  | Yaml -> simple "yaml"
  | Legacy { module_name; export } ->
      "legacy-modes/mode/" ^ module_name ^ ":" ^ export
  | Legacy_asn1 -> "legacy-modes/mode/asn1:asn1({})"

let check_catalog () =
  let catalog = Catalog.languages () in
  let check_row (label, aliases, extensions, has_filename, expected_route) d =
    eq "catalog ordering and names" label (name d);
    eq (label ^ " aliases") aliases (List.map utf8 (D.aliases d));
    eq (label ^ " extensions") extensions (List.map utf8 (D.extensions d));
    eq (label ^ " filename predicate") has_filename (Option.is_some (D.filename d));
    check (label ^ " initially unloaded") (Option.is_none (D.support d));
    match !(D.load d) with
    | Async.Done (Error (Unavailable request)) ->
        eq (label ^ " load request") expected_route (route request)
    | _ -> failwith (label ^ " should report a missing provider")
  in
  List.iter2 check_row Oracle_cases.catalog catalog;

  List.iter
    (fun (filename, expected, matches) ->
      let input = text filename in
      eq ("filename " ^ filename) expected (name_of (D.match_filename catalog input));
      let matches_predicate d =
        match D.filename d with Some test -> test input | None -> false
      in
      eq ("predicate " ^ filename) matches
        (List.filter_map
           (fun d -> if matches_predicate d then Some (name d) else None)
           catalog))
    Oracle_cases.filenames;

  let aliases = Hashtbl.create 256 and extensions = Hashtbl.create 256 in
  let add_first table label key =
    if not (Hashtbl.mem table key) then Hashtbl.add table key label
  in
  List.iter
    (fun (label, names, exts, _, _) ->
      List.iter (add_first aliases label) names;
      List.iter (add_first extensions label) exts)
    Oracle_cases.catalog;
  Hashtbl.iter
    (fun input expected ->
      eq ("catalog name " ^ input) (Some expected)
        (name_of (D.match_language_name ~fuzzy:false catalog (text input))))
    aliases;
  Hashtbl.iter
    (fun ext _ ->
      (* Upstream uses only the suffix after the final dot. *)
      let suffix = List.hd (List.rev (String.split_on_char '.' ext)) in
      eq ("catalog extension " ^ ext) (Hashtbl.find_opt extensions suffix)
        (name_of (D.match_filename catalog (text ("file." ^ ext)))))
    extensions;

  List.iter
    (fun (input, exact, fuzzy) ->
      let input_text = text input in
      eq ("exact name " ^ input) exact
        (name_of (D.match_language_name ~fuzzy:false catalog input_text));
      eq ("fuzzy name " ^ input) fuzzy
        (name_of (D.match_language_name catalog input_text)))
    Oracle_cases.names;
  let filename = Utf16.append (Utf16.from_code_point 0xd800) (text ".js") in
  eq "filename with a lone surrogate" (Some "JavaScript")
    (name_of (D.match_filename catalog filename))

let check_loading () =
  let open Codemirror_ml_language in
  let module Tokenizer = Codemirror_ml_streamparser.Stream_parser in
  let tokenizer =
    Tokenizer.create ~start_state:(fun _ -> ()) ~copy_state:Fun.id
      (fun stream () ->
        Stream_parser.String_stream.skip_to_end stream;
        None)
  in
  let support = Language.Support.create (Stream_parser.define tokenizer) in
  let failure, reject = Async.pending () and success, resolve = Async.pending () in
  let attempts = ref 0 in
  let load request =
    eq "request dispatched for .tsx" (Javascript Tsx) request;
    incr attempts;
    if !attempts = 1 then failure else success
  in
  let catalog = Catalog.languages ~load () in
  let find catalog = Option.get (D.match_filename catalog (text "file.tsx")) in
  let d = find catalog in
  eq "discovery keeps loading lazy" 0 !attempts;
  let first = D.load d in
  check "in-flight failure is shared" (D.load d == first);
  let error = Failed { request = Javascript Tsx; cause = "temporary" } in
  reject (Error error);
  eq "typed error reaches caller" (Async.Done (Error error)) !first;
  check "failed load leaves support empty" (Option.is_none (D.support d));
  let second = D.load d in
  check "retry creates a new in-flight load" (second != first);
  check "in-flight retry is shared" (D.load d == second);
  resolve (Ok support);
  check "successful operation is retained" (D.load d == second);
  check "success returns the supplied support"
    (match !second with Async.Done (Ok actual) -> actual == support | _ -> false);
  check "visible support is the supplied object" (Option.get (D.support d) == support);
  check "another catalog has a distinct cache"
    (Option.is_none (D.support (find (Catalog.languages ~load ()))));
  eq "one provider invocation per attempt" 2 !attempts

let check_bundled_providers () =
  let module Builtin = Codemirror_ml_language_data_builtin.Make (Async) in
  let module State = Codemirror_ml_state in
  let module Language = Codemirror_ml_language.Language in
  let module Tree = Lezer_common.Tree in
  let bundled = Builtin.languages () in
  let check_provider (filename, source, top) =
    let description = Option.get (D.match_filename bundled (text filename)) in
    let support =
      match !(D.load description) with
      | Async.Done (Ok support) -> support
      | _ -> failwith ("No bundled support for " ^ filename)
    in
    let state =
      State.Editor_state.create
        ~doc:(State.Change_set.String (State.Utf16.of_utf8 source))
        ~extensions:(State.Extension.group
          [ Language.Support.extension support;
            State.Facet.of_ Language.parse_clock (fun () -> 0.) ])
        ()
    in
    let tree = Language.syntax_tree state in
    eq filename top (Tree.Syntax_node.name (Tree.top_node tree));
    check (filename ^ " UTF-16 length") (Tree.length tree = Utf16.length (text source))
  in
  List.iter check_provider
    [ ("file.java", {|class Example { String value = "🌿"; }|}, "Program");
      ("file.json", {|{"value": "🌿"}|}, "JsonText");
      ("file.wat", {|(module (data "🌿"))|}, "Module") ]

let cases =
  [
    ("pinned catalog metadata, discovery and load contracts", fun () ->
      check_catalog ();
      check_loading ());
    ("bundled catalog installs production parsers", check_bundled_providers);
  ]

let () =
  List.iter (fun (_, run) -> run ()) cases;
  print_endline "Language data catalog and loader contract passed"
