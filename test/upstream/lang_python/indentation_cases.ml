(* Ported from @codemirror/lang-python 6.2.1, test/test-indent.ts, at
   b29a2dd8f52bd1f3194d9a0d1d65631cda1c3c47.
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others.
   SPDX-License-Identifier: MIT *)

open Codemirror_ml_language
open Codemirror_ml_state
open Codemirror_ml_lang_python

let check source_lines () =
  let rec drop_leading_newlines = function
    | "" :: rest -> drop_leading_newlines rest
    | lines -> lines
  in
  let lines = drop_leading_newlines source_lines in
  let doc = Utf16.of_utf8 (String.concat "\n" lines) in
  let state =
    Editor_state.create ~doc:(Change_set.String doc)
      ~extensions:
        (Extension.group
           [
             Language.extension (Language.Support.language (python ()));
             Facet.of_ Language.parse_clock (fun () -> 0.);
           ])
      ()
  in
  assert (Language.syntax_tree_available state);
  let pos = ref 0 in
  List.iteri
    (fun i line ->
      let length = String.length line in
      let rec leading_whitespace column =
        if column = length then column
        else
          match line.[column] with
          | ' ' | '\t' | '\r' | '\011' | '\012' -> leading_whitespace (column + 1)
          | _ -> column
      in
      let expected = leading_whitespace 0 in
      let actual = Indent.get_indentation_at state !pos in
      if actual <> Some expected then
        failwith
          (Printf.sprintf "indent=%s (line-number=%d), expected indent=%d"
             (match actual with Some value -> string_of_int value | None -> "null")
             (i + 1) expected);
      pos := !pos + Utf16.length (Utf16.of_utf8 line) + 1)
    lines

let upstream_indentation_cases =
  [
    ( "python indentation indents bodies",
      check
        [
          "";
          "def foo():";
          "  bar";
          "  baz";
          "";
          "";
        ] );
    ( "python indentation indents function arg lists",
      check
        [
          "";
          "foo(";
          "  bar,";
          "  baz";
          ")";
        ] );
    ( "python indentation indents nested bodies",
      check
        [
          "";
          "def foo():";
          "  if True:";
          "    a";
          "  elif False:";
          "    b";
          "  else:";
          "    c";
          "";
        ] );
    ( "python indentation dedents except",
      check
        [
          "";
          "try:";
          "  foo()";
          "except e:";
          "  bar()";
          "";
        ] );
    ( "python indentation multi-line-block try-except",
      check
        [
          "";
          "try:";
          "  foo()";
          "  fooz()";
          "except e:";
          "  bar()";
          "  barz()";
          "finally:";
          "  baz()";
          "  bazz()";
          "";
        ] );
    ( "python indentation multi-line-nested-block try-except",
      check
        [
          "";
          "try:";
          "  foo()";
          "  fooz()";
          "  try:";
          "    inner()";
          "    inner2()";
          "  except e2:";
          "    f3()";
          "    f4()";
          "  else:";
          "    f5()";
          "    f6()";
          "  finally:";
          "    f7()";
          "    f8()";
          "except e:";
          "  bar()";
          "  barz()";
          "finally:";
          "  baz()";
          "  bazz()";
          "";
        ] );
    ( "python indentation match-case",
      check
        [
          "";
          "match x:";
          "  case 1:";
          "    foo()";
          "  case 2:";
          "    bar()";
          "  case _:";
          "    bar()";
          "";
        ] );
    ( "python indentation match-case-multi-line-block",
      check
        [
          "";
          "def func():";
          "  match x:";
          "    case 1:";
          "      foo()";
          "      fooz()";
          "    case 2:";
          "      bar()";
          "      bar()";
          "      bar()";
          "      match y:";
          "        case 3:";
          "          bar()";
          "        case 4:";
          "          bar()";
          "    case _:";
          "      bar()";
          "";
        ] );
    ( "python indentation class-with-decorators",
      check
        [
          "";
          "@decorator1";
          "@decorator2(";
          "  param1,";
          "  param2";
          ")";
          "class MyClass:";
          "  def method(self):";
          "    pass";
          "";
        ] );
    ( "python indentation list-comprehension",
      check
        [
          "";
          "result = [";
          "  x * y";
          "  for x in range(10)";
          "  for y in range(5)";
          "  if x > y";
          "]";
          "";
        ] );
    ( "python indentation multi-line-expressions",
      check
        [
          "";
          "result = (";
          "  very_long_variable_name +";
          "  another_long_variable *";
          "  some_computation(";
          "    arg1,";
          "    arg2";
          "  )";
          ")";
          "";
        ] );
    ( "python indentation async-function-and-with",
      check
        [
          "";
          "async def process_data():";
          "  async with context() as ctx:";
          "    result = await ctx.fetch(";
          "      url,";
          "      timeout=30";
          "    )";
          "    return result";
          "";
        ] );
    ( "python indentation nested-functions",
      check
        [
          "";
          "def outer():";
          "  x = 1";
          "  def inner1():";
          "    y = 2";
          "    def inner2():";
          "      z = 3";
          "      return x + y + z";
          "    return inner2()";
          "  return inner1()";
          "";
        ] );
    ( "python indentation type-hints-and-annotations",
      check
        [
          "";
          "def process_data(";
          "  data: list[str],";
          "  config: dict[str, Any]";
          ") -> tuple[int, str]:";
          "  result: Optional[str] = None";
          "  if data:";
          "    result = data[0]";
          "  return len(data), result";
          "";
        ] );
    ( "python indentation multi-line-dict-comprehension",
      check
        [
          "";
          "config = {";
          "  key: value";
          "  for key, value in items";
          "  if is_valid(";
          "    key,";
          "    value";
          "  )";
          "}";
          "";
        ] );
    ( "python indentation multi-line-with-comments",
      check
        [
          "";
          "def process(";
          "  x: int,  # The input value";
          "  y: float  # The coefficient";
          "):";
          "  # Compute first step";
          "  result = x * y";
          "  ";
          "  # Apply additional processing";
          "  if result > 0:";
          "    # Positive case";
          "    return result";
          "  else:";
          "    # Negative case";
          "    return -result";
          "";
        ] );
  ]

let () =
  List.iter
    (fun (title, run) ->
      try run () with exn -> failwith (title ^ ": " ^ Printexc.to_string exn))
    upstream_indentation_cases;
  Printf.printf "Python indentation: %d upstream cases passed\n"
    (List.length upstream_indentation_cases)
