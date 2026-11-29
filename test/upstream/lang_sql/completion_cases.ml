(* Port of @codemirror/lang-sql test/test-complete.ts at 62abf00f18da6146b8de63f654a48b0faabd9f7a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_lang_sql
open Codemirror_ml_language
open Codemirror_ml_state
module Completion = Codemirror_ml_autocomplete.Completion
module Editor = Codemirror_ml_autocomplete.Editor

let text value = Utf16.of_utf8 value |> Utf16.to_code_units

let host =
  { Editor.apply_snippet = (fun _ () _ ~from:_ ~to_:_ -> assert false) }

let get ?(explicit = false) ?(keywords = false) config marked =
  let cur = String.index marked '|' in
  let prefix = String.sub marked 0 cur |> Utf16.of_utf8 in
  let doc =
    String.sub marked (cur + 1) (String.length marked - cur - 1)
    |> Utf16.of_utf8
  in
  let pos = Utf16.length prefix in
  let doc = Utf16.append prefix doc in
  let dialect = config.dialect in
  let language = Language.Lr_language.language (language dialect) in
  let source =
    if keywords then
      keyword_completion_source dialect ~upper_case:config.upper_case_keywords
        ?build:config.keyword_completion
    else schema_completion_source config
  in
  let extensions =
    Extension.group
      [
        extension dialect;
        Facet.of_ (Language.data language)
          (Language.Data.set Completion.language_data (Editor.bind source) Language.Data.empty);
        Facet.of_ Language.parse_clock (fun () -> 0.);
      ]
  in
  let state =
    Editor_state.create ~doc:(Change_set.String doc)
      ~selection:(Selection.single pos) ~extensions ()
  in
  let source = List.hd (Editor.sources_at state ~pos) in
  let activation = if explicit then Completion.Explicit else Implicit in
  let context =
    {
      Completion.state;
      pos;
      activation;
      view = None;
      aborted = (fun () -> false);
      on_abort = (fun ~on_doc_change:_ _ -> ());
    }
  in
  match Completion.run_source source context with
  | Completion.Immediate result -> result
  | Async _ -> failwith "Unexpected asynchronous SQL source"

let compare_text a b =
  let len_a = Array.length a and len_b = Array.length b in
  let rec compare_at index =
    if index >= min len_a len_b then Int.compare len_a len_b
    else
      let difference = Int.compare a.(index) b.(index) in
      if difference = 0 then compare_at (index + 1) else difference
  in
  compare_at 0

let str = function
  | None -> ""
  | Some result ->
      let boost opt = Option.value opt.Completion.boost ~default:0. in
      let order a b =
        let boosted = Float.compare (boost b) (boost a) in
        if boosted = 0 then compare_text a.Completion.label b.Completion.label
        else boosted
      in
      List.stable_sort order result.Completion.options
      |> List.map (fun opt ->
          let units =
            match opt.Completion.apply with
            | Default_label -> opt.label
            | Insert_text units -> units
            | Custom _ -> failwith "Unexpected custom apply"
          in
          Utf16.to_utf8 (Utf16.of_code_units units))
      |> String.concat ", "

let expect ?explicit config doc expected =
  let actual = str (get ?explicit config doc) in
  if actual <> expected then
    failwith (Printf.sprintf "%S expected %S, got %S" doc expected actual)

let required = function
  | Some result -> result
  | None -> failwith "Expected a result"

let first config doc = List.hd (required (get config doc)).options
let default = { default_config with dialect = postgresql }
let config named = { default with schema = Some (Namespaces named) }
let columns names = Columns (List.map (fun name -> Column name) names)

let typed name kind =
  { build = (fun _ -> Completion.make ~kind:(text kind) (text name)) }

let schema1 =
  config
    [
      ("users", columns [ "name"; "id"; "address" ]);
      ("products", columns [ "name"; "cost"; "description" ]);
    ]

let schema2 =
  config
    [
      ("public.users", columns [ "email"; "id" ]);
      ("other.users", columns [ "name"; "id" ]);
    ]

let completion_cases =
  [
    ( "SQL completion completes table names",
      fun () -> expect schema1 "select u|" "products, users" );
    ( "SQL completion completes quoted table names",
      fun () -> expect schema1 {|select "u||} {|"products", "users"|} );
    ( "SQL completion completes table names under schema",
      fun () -> expect schema2 "select public.u|" "users" );
    ( "SQL completion completes quoted table names under schema",
      fun () -> expect schema2 {|select public."u||} {|"users"|} );
    ( "SQL completion completes quoted table names under quoted schema",
      fun () -> expect schema2 {|select "public"."u||} {|"users"|} );
    ( "SQL completion completes column names",
      fun () -> expect schema1 "select users.|" "address, id, name" );
    ( "SQL completion completes quoted column names",
      fun () -> expect schema1 {|select users."||} {|"address", "id", "name"|}
    );
    ( "SQL completion completes column names in quoted tables",
      fun () -> expect schema1 {|select "users".||} "address, id, name" );
    ( "SQL completion completes column names in tables for a specific schema",
      fun () ->
        expect schema2 "select public.users.|" "email, id";
        expect schema2 "select other.users.|" "id, name" );
    ( "SQL completion completes quoted column names in tables for a specific \
       schema",
      fun () ->
        expect schema2 {|select public.users."||} {|"email", "id"|};
        expect schema2 {|select other.users."||} {|"id", "name"|} );
    ( "SQL completion completes column names in quoted tables for a specific \
       schema",
      fun () ->
        expect schema2 {|select public."users".||} "email, id";
        expect schema2 {|select other."users".||} "id, name" );
    ( "SQL completion completes column names in quoted tables for a specific \
       quoted schema",
      fun () ->
        expect schema2 {|select "public"."users".||} "email, id";
        expect schema2 {|select "other"."users".||} "id, name" );
    ( "SQL completion completes quoted column names in quoted tables for a \
       specific quoted schema",
      fun () ->
        expect schema2 {|select "public"."users"."||} {|"email", "id"|};
        expect schema2 {|select "other"."users"."||} {|"id", "name"|} );
    ( "SQL completion completes column names in bracket quoted tables with MSSQL",
      fun () ->
        let config = { schema2 with dialect = mssql } in
        expect config "select [public].[users].|" "email, id";
        expect config "select [other].[users].|" "id, name" );
    ( "SQL completion completes column names of aliased tables",
      fun () ->
        List.iter
          (fun doc -> expect schema1 doc "address, id, name")
          [
            "select u.| from users u";
            "select u.| from users as u";
            "select u.| from (SELECT * FROM something u) join users u";
            "select * from users u where u.|";
            "select * from users as u where u.|";
            "select * from (SELECT * FROM something u) join users u where u.|";
          ] );
    ( "SQL completion completes column names of aliased quoted tables",
      fun () ->
        List.iter
          (fun doc -> expect schema1 doc "address, id, name")
          [
            {|select u.| from "users" u|};
            {|select u.| from "users" as u|};
            {|select * from "users" u where u.||};
            {|select * from "users" as u where u.||};
          ] );
    ( "SQL completion completes column names of aliased tables for a specific \
       schema",
      fun () -> expect schema2 "select u.| from public.users u" "email, id" );
    ( "SQL completion completes column names in aliased quoted tables for a \
       specific schema",
      fun () -> expect schema2 {|select u.| from public."users" u|} "email, id"
    );
    ( "SQL completion completes column names in aliased quoted tables for a \
       specific quoted schema",
      fun () ->
        expect schema2 {|select u.| from "public"."users" u|} "email, id" );
    ( "SQL completion completes aliased table names",
      fun () ->
        expect schema2 "select a| from a.b as ab join auto au"
          "ab, au, other, public" );
    ( "SQL completion completes bracket quoted aliases with MSSQL",
      fun () ->
        let config = { schema2 with dialect = mssql } in
        expect config "select u.| from public.users [u]" "email, id";
        expect config "select [u].| from public.users u" "email, id" );
    ( "SQL completion includes closing quote in completion",
      fun () -> assert ((required (get schema1 {|select "u|"|})).to_ = Some 10)
    );
    ( "SQL completion keeps extra table completion properties",
      fun () ->
        let config =
          {
            (config [ ("users", columns [ "id" ]) ]) with
            tables = [ typed "users" "keyword" ];
          }
        in
        assert ((first config "select u|").kind = Some (text "keyword")) );
    ( "SQL completion keeps extra column completion properties",
      fun () ->
        let config =
          config [ ("users", Columns [ Option (typed "id" "keyword") ]) ]
        in
        assert ((first config "select users.|").kind = Some (text "keyword")) );
    ( "SQL completion supports a default table",
      fun () ->
        expect
          { schema1 with default_table = Some "users" }
          "select i|" "address, id, name, products, users" );
    ( "SQL completion supports alternate quoting styles",
      fun () ->
        expect
          { schema1 with dialect = mysql }
          "select `u|" "`products`, `users`";
        expect
          { schema1 with dialect = mssql }
          "select [u|" "[products], [users]" );
    ( "SQL completion doesn't complete without identifier",
      fun () -> expect schema1 "select |" "" );
    ( "SQL completion does complete explicitly without identifier",
      fun () -> expect ~explicit:true schema1 "select |" "products, users" );
    ( "SQL completion adds identifiers for non-word completions",
      fun () ->
        let config = config [ ("foo", columns [ "b c"; "b-c"; "bup" ]) ] in
        expect config "foo.b|" {|"b c", "b-c", bup|};
        expect { config with dialect = mysql } "foo.b|" "`b c`, `b-c`, bup" );
    ( "SQL completion adds identifiers for upper case completions",
      fun () ->
        let config = config [ ("foo", columns [ "Column"; "cell" ]) ] in
        expect config "foo.c|" {|"Column", cell|};
        let dialect =
          define { (spec postgresql) with case_insensitive_identifiers = true }
        in
        expect { config with dialect } "foo.c|" "Column, cell" );
    ( "SQL completion can add MSSQL-style brackets as identifier quotes",
      fun () ->
        let dialect = define { (spec mssql) with identifier_quotes = "[" } in
        let config = { (config [ ("Foo", columns [ "Bar" ]) ]) with dialect } in
        expect config "[Foo].b|" "[Bar]" );
    ( "SQL completion supports nesting more than two deep",
      fun () ->
        let config = config [ ("one.two.three", columns [ "four" ]) ] in
        expect config "o|" "one";
        expect config "one.|" "two";
        expect config "one.two.|" "three";
        expect config "one.two.three.|" "four" );
    ( "SQL completion supports escaped dots in table names",
      fun () ->
        let config = config [ ({|db\.conf|}, columns [ "abc" ]) ] in
        expect config "db|" {|"db.conf"|};
        expect config {|"db.conf".||} "abc" );
    ( "SQL completion supports nested schema declarations",
      fun () ->
        let config =
          config
            [
              ("public", Namespaces [ ("users", columns [ "email"; "id" ]) ]);
              ("other", Namespaces [ ("users", columns [ "name"; "id" ]) ]);
              ("plain", columns [ "one"; "two" ]);
            ]
        in
        expect config "pl|" "other, plain, public";
        expect config "plain.|" "one, two";
        expect config "public.u|" "users";
        expect config "public.users.e|" "email, id" );
    ( "SQL completion supports self fields to specify table/schema completions",
      fun () ->
        let config =
          config
            [
              ( "foo",
                Self
                  ( typed "foo" "keyword",
                    Namespaces
                      [
                        ( "bar",
                          Self (typed "bar" "constant", columns [ "a"; "b" ]) );
                      ] ) );
            ]
        in
        assert ((first config "select f|").kind = Some (text "keyword"));
        assert ((first config "select foo.|").kind = Some (text "constant"));
        assert (List.length (required (get config "select foo.|")).options = 1)
    );
    ( "SQL completion can complete keywords",
      fun () ->
        let result = required (get ~keywords:true default "s|") in
        assert (
          List.exists
            (fun option -> option.Completion.label = text "select")
            result.options) );
    ( "SQL completion can complete upper-case keywords",
      fun () ->
        let result =
          required
            (get ~keywords:true
               { default with upper_case_keywords = true }
               "s|")
        in
        assert (
          List.exists
            (fun option -> option.Completion.label = text "SELECT")
            result.options) );
    ( "SQL completion can transform keyword completions",
      fun () ->
        let config =
          {
            default with
            keyword_completion = Some (fun ~label ~kind:_ -> typed label "x");
          }
        in
        let result = required (get ~keywords:true config "s|") in
        assert (
          List.for_all
            (fun option -> option.Completion.kind = Some (text "x"))
            result.options) );
  ]
