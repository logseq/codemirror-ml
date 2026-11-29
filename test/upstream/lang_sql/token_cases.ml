(* Port of @codemirror/lang-sql test/test-tokens.ts at 62abf00f18da6146b8de63f654a48b0faabd9f7a.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

open Codemirror_ml_lang_sql
open Lezer_common

let bigquery = define { default_spec with treat_bits_as_bytes = true }

let check_tree expected spans tree =
  let actual = Tree.to_string tree in
  if actual <> expected then
    failwith (Printf.sprintf "expected tree %s\nactual tree %s" expected actual);
  let actual_spans = ref [] in
  Tree.iterate
    ~enter:(fun cursor ->
      actual_spans :=
        ( Tree_cursor.name cursor,
          Tree_cursor.from cursor,
          Tree_cursor.to_ cursor )
        :: !actual_spans;
      true)
    tree;
  let show spans =
    List.map
      (fun (name, from, to_) -> Printf.sprintf "%s:%d-%d" name from to_)
      spans
    |> String.concat ", "
  in
  let actual_spans = List.rev !actual_spans in
  if actual_spans <> spans then
    failwith
      (Printf.sprintf "expected spans %s\nactual spans %s" (show spans)
         (show actual_spans))

let check dialect doc expected spans =
  let parser =
    Codemirror_ml_language.Language.Lr_language.parser (language dialect)
  in
  let tree =
    Lezer_lr.Parse.parse parser (Input.of_text (Input.Text.of_utf8 doc))
  in
  check_tree expected spans tree

(* The two PostgreSQL registrations have identical titles. Match those by
   their original source lines when validating the coverage ledger. *)
let token_duplicate_cases =
  [
    ( 27,
      fun () ->
        check postgresql "SELECT b'0101'" "Script(Statement(Keyword,Bits))"
          [
            ("Script", 0, 14);
            ("Statement", 0, 14);
            ("Keyword", 0, 6);
            ("Bits", 7, 14);
          ] );
    ( 31,
      fun () ->
        check postgresql "SELECT B'0101'" "Script(Statement(Keyword,Bits))"
          [
            ("Script", 0, 14);
            ("Statement", 0, 14);
            ("Keyword", 0, 6);
            ("Bits", 7, 14);
          ] );
  ]

let token_cases =
  [
    ( "Parse MySQL tokens parses quoted bit-value literals",
      fun () ->
        check mysql "SELECT b'0101'" "Script(Statement(Keyword,Bits))"
          [
            ("Script", 0, 14);
            ("Statement", 0, 14);
            ("Keyword", 0, 6);
            ("Bits", 7, 14);
          ] );
    ( "Parse MySQL tokens parses unquoted bit-value literals",
      fun () ->
        check mysql "SELECT 0b01" "Script(Statement(Keyword,Bits))"
          [
            ("Script", 0, 11);
            ("Statement", 0, 11);
            ("Keyword", 0, 6);
            ("Bits", 7, 11);
          ] );
    ( "Parse PostgreSQL tokens parses quoted bit-value literals",
      List.assoc 27 token_duplicate_cases );
    ( "Parse PostgreSQL tokens parses quoted bit-value literals",
      List.assoc 31 token_duplicate_cases );
    ( "Parse PostgreSQL tokens parses double dollar quoted string literals",
      fun () ->
        check postgresql "SELECT $$hello$$" "Script(Statement(Keyword,String))"
          [
            ("Script", 0, 16);
            ("Statement", 0, 16);
            ("Keyword", 0, 6);
            ("String", 7, 16);
          ] );
    ( "Parse PostgreSQL tokens parses tagged double dollar quoted string \
       literals",
      fun () ->
        check postgresql "SELECT $body$\nhello\n$body$"
          "Script(Statement(Keyword,String))"
          [
            ("Script", 0, 26);
            ("Statement", 0, 26);
            ("Keyword", 0, 6);
            ("String", 7, 26);
          ] );
    ( "Parse BigQuery tokens parses quoted bytes literals in single quotes",
      fun () ->
        check bigquery "SELECT b'abcd'" "Script(Statement(Keyword,Bytes))"
          [
            ("Script", 0, 14);
            ("Statement", 0, 14);
            ("Keyword", 0, 6);
            ("Bytes", 7, 14);
          ] );
    ( "Parse BigQuery tokens parses quoted bytes literals in double quotes",
      fun () ->
        check bigquery "SELECT b\"abcd\"" "Script(Statement(Keyword,Bytes))"
          [
            ("Script", 0, 14);
            ("Statement", 0, 14);
            ("Keyword", 0, 6);
            ("Bytes", 7, 14);
          ] );
    ( "Parse BigQuery tokens parses bytes literals in single quotes",
      fun () ->
        check bigquery "SELECT b'0101'" "Script(Statement(Keyword,Bytes))"
          [
            ("Script", 0, 14);
            ("Statement", 0, 14);
            ("Keyword", 0, 6);
            ("Bytes", 7, 14);
          ] );
    ( "Parse BigQuery tokens parses bytes literals in double quotes",
      fun () ->
        check bigquery "SELECT b\"0101\"" "Script(Statement(Keyword,Bytes))"
          [
            ("Script", 0, 14);
            ("Statement", 0, 14);
            ("Keyword", 0, 6);
            ("Bytes", 7, 14);
          ] );
    ( "Parse PL/SQL tokens parses alternative quoting mechanism - []",
      fun () ->
        check plsql "SELECT q'[foo'bar]' FROM DUAL"
          "Script(Statement(Keyword,String,Keyword,Identifier))"
          [
            ("Script", 0, 29);
            ("Statement", 0, 29);
            ("Keyword", 0, 6);
            ("String", 7, 19);
            ("Keyword", 20, 24);
            ("Identifier", 25, 29);
          ] );
    ( "Parse PL/SQL tokens parses alternative quoting mechanism - {}",
      fun () ->
        check plsql "SELECT q'{foo'bar}' FROM DUAL"
          "Script(Statement(Keyword,String,Keyword,Identifier))"
          [
            ("Script", 0, 29);
            ("Statement", 0, 29);
            ("Keyword", 0, 6);
            ("String", 7, 19);
            ("Keyword", 20, 24);
            ("Identifier", 25, 29);
          ] );
    ( "Parse PL/SQL tokens parses alternative quoting mechanism - <>",
      fun () ->
        check plsql "SELECT q'<foo'bar>' FROM DUAL"
          "Script(Statement(Keyword,String,Keyword,Identifier))"
          [
            ("Script", 0, 29);
            ("Statement", 0, 29);
            ("Keyword", 0, 6);
            ("String", 7, 19);
            ("Keyword", 20, 24);
            ("Identifier", 25, 29);
          ] );
    ( "Parse PL/SQL tokens parses alternative quoting mechanism - ()",
      fun () ->
        check plsql "SELECT q'(foo'bar)' FROM DUAL"
          "Script(Statement(Keyword,String,Keyword,Identifier))"
          [
            ("Script", 0, 29);
            ("Statement", 0, 29);
            ("Keyword", 0, 6);
            ("String", 7, 19);
            ("Keyword", 20, 24);
            ("Identifier", 25, 29);
          ] );
    ( "Parse PL/SQL tokens parses alternative quoting mechanism - custom",
      fun () ->
        check plsql "SELECT q'~foo'bar~' FROM DUAL"
          "Script(Statement(Keyword,String,Keyword,Identifier))"
          [
            ("Script", 0, 29);
            ("Statement", 0, 29);
            ("Keyword", 0, 6);
            ("String", 7, 19);
            ("Keyword", 20, 24);
            ("Identifier", 25, 29);
          ] );
    ( "Parse PL/SQL tokens parses alternative quoting mechanism - uppercase Q",
      fun () ->
        check plsql "SELECT Q'~foo'bar~' FROM DUAL"
          "Script(Statement(Keyword,String,Keyword,Identifier))"
          [
            ("Script", 0, 29);
            ("Statement", 0, 29);
            ("Keyword", 0, 6);
            ("String", 7, 19);
            ("Keyword", 20, 24);
            ("Identifier", 25, 29);
          ] );
    ( "Parse PL/SQL tokens parses alternative quoting mechanism - unclosed",
      fun () ->
        check plsql "SELECT q'~foo'bar' FROM DUAL"
          "Script(Statement(Keyword,String))"
          [
            ("Script", 0, 28);
            ("Statement", 0, 28);
            ("Keyword", 0, 6);
            ("String", 7, 28);
          ] );
    ( "Parse MSSQL tokens parses brackets as QuotedIdentifier",
      fun () ->
        check mssql "SELECT * FROM [tblTest]"
          "Script(Statement(Keyword,Operator,Keyword,QuotedIdentifier))"
          [
            ("Script", 0, 23);
            ("Statement", 0, 23);
            ("Keyword", 0, 6);
            ("Operator", 7, 8);
            ("Keyword", 9, 13);
            ("QuotedIdentifier", 14, 23);
          ] );
  ]
