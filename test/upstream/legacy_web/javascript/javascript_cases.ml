(* Expected stream behavior from @codemirror/legacy-modes 6.5.5. *)
open Codemirror_ml_legacy_modes
module S = Mode.Stream

let tokens parser state source =
  let stream = S.create ~indent_unit:2 ~tab_size:4 source in
  let rec read retries tokens =
    if S.eol stream then List.rev tokens
    else
      let start = S.pos stream in
      S.set_start stream start;
      let style = parser.Mode.Parser.token stream state in
      let stop = S.pos stream in
      if stop > start then read 0 ((start, stop, style) :: tokens)
      else if retries < 9 then read (retries + 1) tokens
      else failwith (Printf.sprintf "tokenizer stalled at %d" start)
  in
  read 0 []

let trim_start text =
  let length = Mode.Text.length text in
  let rec scan i =
    if i < length && S.is_whitespace_code_unit (Mode.Text.get text i) then
      scan (i + 1)
    else Mode.Text.sub text i (length - i)
  in
  scan 0

let describe_token (start, stop, style) =
  Printf.sprintf "%d-%d%s" start stop
    (match style with None -> "" | Some style -> ":" ^ style)

let check title (parser : _ Mode.t) lines =
  let state = parser.start_state 2 in
  List.iter
    (fun (line, expected_indent, expected) ->
      let source = Mode.text line in
      let actual_indent =
        parser.indent state (trim_start source) ~unit_width:2
      in
      let display = function None -> "null" | Some n -> string_of_int n in
      if actual_indent <> expected_indent then
        failwith
          (Printf.sprintf "%s line %S\nexpected indent %s, got %s" title line
             (display expected_indent) (display actual_indent));
      let actual =
        tokens parser state source |> List.map describe_token
        |> String.concat " "
      in
      if actual <> expected then
        failwith
          (Printf.sprintf "%s line %S\nexpected %s\n     got %s" title line
             expected actual))
    lines

module Data = Codemirror_ml_state.Editor_state.Language_data
module Key = Codemirror_ml_state.Typed_key

let find_key (type a) (key : a Key.t) values =
  let find : Data.value -> a option =
   fun (Data.Value (other, value)) ->
    match Key.equal key other with Some Key.Refl -> Some value | None -> None
  in
  List.find_map find values

let metadata (parser : _ Mode.t) name has_comments =
  assert (parser.name = name);
  assert parser.merge_tokens;
  let data = Option.get parser.language_data in
  let comments = find_key Mode.comment_tokens data in
  if has_comments then
    assert (
      comments
      = Some
          { Mode.line = Some "//"; block = Some { open_ = "/*"; close = "*/" } })
  else assert (comments = None);
  assert (find_key Mode.electric_input data = None);
  assert (
    find_key Mode.close_brackets data = Some [ "("; "["; "{"; "'"; "\""; "`" ]);
  assert (
    Mode.Text.equal (Option.get (find_key Data.word_chars data)) (Mode.text "$"));
  let on_input = Option.get (find_key Mode.indent_on_input data) in
  List.iter
    (fun text -> assert (on_input (Mode.text text)))
    [ "  case 'x':"; "\tdefault:"; "{"; " }" ];
  List.iter
    (fun text -> assert (not (on_input (Mode.text text))))
    [ "case 'x'"; "default :"; " } "; "else {" ]

let check_copies () =
  let parser = Javascript.javascript in
  let state = parser.start_state 2 in
  ignore (tokens parser state (Mode.text "function foo(v) {"));
  let copy = parser.copy_state state in
  ignore (tokens parser state (Mode.text "  const x = 1;"));
  ignore (tokens parser state (Mode.text "}"));
  assert (tokens parser state (Mode.text "v") = [ (0, 1, Some "variable") ]);
  assert (
    tokens parser copy (Mode.text "x + v")
    = [
        (0, 1, Some "variable");
        (1, 2, None);
        (2, 3, Some "operator");
        (3, 4, None);
        (4, 5, Some "variableName.local");
      ])

let check_surrogates () =
  let parser = Javascript.javascript in
  let state = parser.start_state 2 in
  let line =
    Result.get_ok (Mode.Text.of_code_units [| 0xd800; 0x20; 0xdc00 |])
  in
  assert (
    tokens parser state line
    = [ (0, 1, Some "variable"); (1, 2, None); (2, 3, Some "variable") ])

let check_shared_alignment () =
  let parser = Javascript.javascript in
  let state = parser.start_state 2 in
  ignore (tokens parser state (Mode.text "call("));
  let copy = parser.copy_state state in
  let indent () = parser.indent copy (Mode.text "x") ~unit_width:2 in
  assert (indent () = Some 2);
  let tail = S.create ~tab_size:4 ~indent_unit:2 (Mode.text "call(a") in
  S.set_pos tail 5;
  S.set_start tail 5;
  assert (parser.token tail state = Some "variable");
  assert (indent () = Some 5)

let () =
  metadata Javascript.javascript "javascript" true;
  metadata Javascript.typescript "typescript" true;
  metadata Javascript.json "json" false;
  metadata Javascript.jsonld "json" false;
  check_copies ();
  check_shared_alignment ();
  check_surrogates ();
  check "destructuring" Javascript.javascript
    [
      ( "let [x] = [1]",
        Some 0,
        "0-3:keyword 3-4 4-5 5-6:def 6-7 7-8 8-9:operator 9-10 10-11 \
         11-12:number 12-13" );
    ];
  check "tokenizer" Javascript.javascript
    [
      ("#!/usr/bin/env node", Some 0, "0-19:meta");
      ("  <!-- first comment", Some 2, "0-2 2-20:comment");
      ("\t--> second comment", Some 2, "0-1 1-19:comment");
      ( "let r = /[/][\\\\\\]]+/gimyus; a / 2; const z = /a/gg;",
        Some 0,
        "0-3:keyword 3-4 4-5:def 5-6 6-7:operator 7-8 8-26:string.special \
         26-27 27-28 28-29:variable 29-30 30-31:operator 31-32 32-33:number \
         33-34 34-35 35-40:keyword 40-41 41-42:def 42-43 43-44:operator 44-45 \
         45-48:string.special 48-50:variable 50-51" );
      ( "let y = 0xFF_FFn + 0b0_1n + 0o7_0 + 0123 + .5e-2 + 3e+5;",
        Some 0,
        "0-3:keyword 3-4 4-5:def 5-6 6-7:operator 7-8 8-16:number 16-17 \
         17-18:operator 18-19 19-25:number 25-26 26-27:operator 27-28 \
         28-33:number 33-34 34-35:operator 35-36 36-40:number 40-41 \
         41-42:operator 42-43 43-48:number 48-49 49-50:operator 50-51 \
         51-55:number 55-56" );
      ( "let a = 1_000n + 2_000.3_4 + 9e + 3E- + 0X1 + 0b2;",
        Some 0,
        "0-3:keyword 3-4 4-5:def 5-6 6-7:operator 7-8 8-14:number 14-15 \
         15-16:operator 16-17 17-26:number 26-27 27-28:operator 28-29 \
         29-30:number 30-31:variable 31-32 32-33:operator 33-34 34-35:number \
         35-36:variable 36-37:operator 37-38 38-39:operator 39-40 40-41:number \
         41-43:variable 43-44 44-45:operator 45-46 46-47:number 47-49:variable \
         49-50" );
      ( "let words = [true, false, undefined, null, NaN, Infinity, this, super];",
        Some 0,
        "0-3:keyword 3-4 4-9:def 9-10 10-11:operator 11-12 12-13 13-17:atom \
         17-18 18-19 19-24:atom 24-25 25-26 26-35:atom 35-36 36-37 37-41:atom \
         41-42 42-43 43-46:atom 46-47 47-48 48-56:atom 56-57 57-58 \
         58-62:keyword 62-63 63-64 64-69:keyword 69-70 70-71" );
      ( "let s = \"abc\\",
        Some 0,
        "0-3:keyword 3-4 4-5:def 5-6 6-7:operator 7-8 8-13:string" );
      ( "   def\" + 'unclosed",
        Some 0,
        "0-3 3-7:string 7-8 8-9:operator 9-10 10-19:string" );
      ( "broken + '\\'escaped' /* continued",
        Some 0,
        "0-6:variable 6-7 7-8:operator 8-9 9-20:string 20-21 21-33:comment" );
      ( " \tstill comment */ + 1;",
        None,
        "0-18:comment 18-19 19-20:operator 20-21 21-22:number 22-23" );
      ( "const t = `old ${r.test('x') ? `nested ${s}` : 1}",
        Some 0,
        "0-5:keyword 5-6 6-7:def 7-8 8-9:operator 9-10 10-17:string.special \
         17-18:variable 18-19 19-23:property 23-24 24-27:string 27-28 28-29 \
         29-30:operator 30-31 31-41:string.special 41-42:variable \
         42-43:string.special 43-44:string.special 44-45 45-46 46-47 \
         47-48:number 48-49:string.special" );
      ( "  tail`; let u = `${/foo/}`;",
        None,
        "0-2 2-7:string.special 7-8 8-9 9-12:keyword 12-13 13-14:def 14-15 \
         15-16:operator 16-17 17-20:string.special 20-25:string.special \
         25-26:string.special 26-27:string.special 27-28" );
      ( "const spread = [...rest], π = $value?.if; #secret; 🍕;",
        Some 0,
        "0-5:keyword 5-6 6-12:def 12-13 13-14:operator 14-15 15-16 16-19:meta \
         19-23:variable 23-24 24-25 25-26 26-27:def 27-28 28-29:operator 29-30 \
         30-36:variable 36-38 38-40:property 40-41 41-42 42-49:property 49-50 \
         50-51 51-53:variable 53-54" );
      ( "let next = async /* between */ (first) => first; async /* hello */ + 3;",
        Some 0,
        "0-3:keyword 3-4 4-8:def 8-9 9-10:operator 10-11 11-16:keyword 16-17 \
         17-30:comment 30-31 31-32 32-37:def 37-38 38-39 39-41:operator 41-42 \
         42-47:variableName.local 47-48 48-49 49-54:variable 54-55 \
         55-66:comment 66-67 67-68:operator 68-69 69-70:number 70-71" );
      ( "arr[a++]-- + b?.c ?? a; (--z); ||= &&= **= >>>= === !==;",
        Some 0,
        "0-3:variable 3-4 4-5:variable 5-7:operator 7-8 8-10:operator 10-11 \
         11-12:operator 12-13 13-14:variable 14-16 16-17:property 17-18 \
         18-20:operator 20-21 21-22:variable 22-23 23-24 24-25 25-27:operator \
         27-28:variable 28-29 29-30 30-31 31-33:operator 33-34:operator 34-35 \
         35-37:operator 37-38:operator 38-39 39-41:operator 41-42:operator \
         42-43 43-46:operator 46-47:operator 47-48 48-51:operator 51-52 \
         52-55:operator 55-56" );
      ( "const multi = [x, --> 3];",
        Some 0,
        "0-5:keyword 5-6 6-11:def 11-12 12-13:operator 13-14 14-15 \
         15-16:variable 16-17 17-18 18-21:operator 21-22 22-23:number 23-24 \
         24-25" );
    ];
  check "statements and scopes" Javascript.javascript
    [
      ( "import foo, {old as value} from \"mod\";",
        Some 0,
        "0-6:keyword 6-7 7-10:def 10-11 11-12 12-13 13-16:def 16-17 \
         17-19:keyword 19-20 20-25:def 25-26 26-27 27-31:keyword 31-32 \
         32-37:string 37-38" );
      ( "import * as ns from \"space\";",
        Some 0,
        "0-6:keyword 6-7 7-8:keyword 8-9 9-11:keyword 11-12 12-14:def 14-15 \
         15-19:keyword 19-20 20-27:string 27-28" );
      ( "import(\"dynamic\"); import.meta;",
        Some 0,
        "0-6:keyword 6-7 7-16:string 16-17 17-18 18-19 19-25:keyword 25-26 \
         26-30:property 30-31" );
      ( "export {value as publicValue}; export * from \"x\";",
        Some 0,
        "0-6:keyword 6-7 7-8 8-13:variable 13-14 14-16:keyword 16-17 \
         17-28:variable 28-29 29-30 30-31 31-37:keyword 37-38 38-39:keyword \
         39-40 40-44:keyword 44-45 45-48:string 48-49" );
      ( "export default function id({a: x = 1, b, ...props}, [q,, r], ...rest) {",
        Some 0,
        "0-6:keyword 6-7 7-14:keyword 14-15 15-23:keyword 23-24 24-26:def \
         26-27 27-28 28-29:property 29-30 30-31 31-32:def 32-33 33-34:operator \
         34-35 35-36:number 36-37 37-38 38-39:def 39-40 40-41 41-44:meta \
         44-49:def 49-50 50-51 51-52 52-53 53-54:def 54-55 55-56 56-57 \
         57-58:def 58-59 59-60 60-61 61-64:meta 64-68:def 68-69 69-70 70-71" );
      ("\tif (x)", Some 2, "0-1 1-3:keyword 3-4 4-5 5-6:variableName.local 6-7");
      ( "\t  return x + arguments.length + q + b;",
        Some 6,
        "0-3 3-9:keyword 9-10 10-11:variableName.local 11-12 12-13:operator \
         13-14 14-23:variableName.local 23-24 24-30:property 30-31 \
         31-32:operator 32-33 33-34:variableName.local 34-35 35-36:operator \
         36-37 37-38:variableName.local 38-39" );
      ( "\telse if (q) {",
        Some 2,
        "0-1 1-5:keyword 5-6 6-8:keyword 8-9 9-10 10-11:variableName.local \
         11-12 12-13 13-14" );
      ( "\t  var flat = r;",
        Some 6,
        "0-3 3-6:keyword 6-7 7-11:def 11-12 12-13:operator 13-14 \
         14-15:variableName.local 15-16" );
      ( "\t  let scoped = rest;",
        Some 6,
        "0-3 3-6:keyword 6-7 7-13:def 13-14 14-15:operator 15-16 \
         16-20:variableName.local 20-21" );
      ( "\t  const f = (a, b = x) => a + b + scoped;",
        Some 6,
        "0-3 3-8:keyword 8-9 9-10:def 10-11 11-12:operator 12-13 13-14 \
         14-15:def 15-16 16-17 17-18:def 18-19 19-20:operator 20-21 \
         21-22:variableName.local 22-23 23-24 24-26:operator 26-27 \
         27-28:variableName.local 28-29 29-30:operator 30-31 \
         31-32:variableName.local 32-33 33-34:operator 34-35 \
         35-41:variableName.local 41-42" );
      ("\t} else", Some 4, "0-1 1-2 2-3 3-7:keyword");
      ( "\t  return flat + scoped;",
        Some 6,
        "0-3 3-9:keyword 9-10 10-14:variableName.local 14-15 15-16:operator \
         16-17 17-23:variable 23-24" );
      ("\ttry {", Some 2, "0-1 1-4:keyword 4-5 5-6");
      ( "\t  throw r;",
        Some 6,
        "0-3 3-8:keyword 8-9 9-10:variableName.local 10-11" );
      ( "\t} catch (err) {",
        Some 4,
        "0-1 1-2 2-3 3-8:keyword 8-9 9-10 10-13:def 13-14 14-15 15-16" );
      ("\t  err;", Some 6, "0-3 3-6:variableName.local 6-7");
      ("\t} catch {", Some 4, "0-1 1-2 2-3 3-8:keyword 8-9 9-10");
      ("\t  debugger;", Some 6, "0-3 3-11:keyword 11-12");
      ("\t} finally {", Some 4, "0-1 1-2 2-3 3-10:keyword 10-11 11-12");
      ( "\t  return () => flat;",
        Some 6,
        "0-3 3-9:keyword 9-10 10-11 11-12 12-13 13-15:operator 15-16 \
         16-20:variableName.local 20-21" );
      ("\t}", Some 4, "0-1 1-2");
      ("}", Some 0, "0-1");
      ( "outer: for (let i of items) {",
        Some 0,
        "0-5:variable 5-6 6-7 7-10:keyword 10-11 11-12 12-15:keyword 15-16 \
         16-17:def 17-18 18-20:keyword 20-21 21-26:variable 26-27 27-28 28-29"
      );
      ( "  for await (const value of stream) { break outer; }",
        Some 2,
        "0-2 2-5:keyword 5-6 6-11:keyword 11-12 12-13 13-18:keyword 18-19 \
         19-24:def 24-25 25-27:keyword 27-28 28-34:variable 34-35 35-36 36-37 \
         37-38 38-43:keyword 43-44 44-49:variable 49-50 50-51 51-52" );
      ( "  switch (i) {",
        Some 2,
        "0-2 2-8:keyword 8-9 9-10 10-11:variableName.local 11-12 12-13 13-14" );
      ("  case 1:", Some 4, "0-2 2-6:keyword 6-7 7-8:number 8-9");
      ( "    foo(i);",
        Some 6,
        "0-4 4-7:variable 7-8 8-9:variableName.local 9-10 10-11" );
      ("  default:", Some 4, "0-2 2-9:keyword 9-10");
      ("    continue;", Some 6, "0-4 4-12:keyword 12-13");
      ("  }", Some 2, "0-2 2-3");
      ("}", Some 0, "0-1");
      ( "do { call() } while (true); with (obj) { field; }",
        Some 0,
        "0-2:keyword 2-3 3-4 4-5 5-9:variable 9-10 10-11 11-12 12-13 13-14 \
         14-19:keyword 19-20 20-21 21-25:atom 25-26 26-27 27-28 28-32:keyword \
         32-33 33-34 34-37:variable 37-38 38-39 39-40 40-41 41-46:variable \
         46-47 47-48 48-49" );
      ( "class Example extends Base {",
        Some 0,
        "0-5:keyword 5-6 6-13:def 13-14 14-21:keyword 21-22 22-26:variable \
         26-27 27-28" );
      ( "  static #thing; static value = { get p() { return 0; }, set p(v) {} };",
        Some 2,
        "0-2 2-8:keyword 8-9 9-15:property 15-16 16-17 17-23:keyword 23-24 \
         24-29:property 29-30 30-31:operator 31-32 32-33 33-34 34-37:property \
         37-38 38-39:property 39-40 40-41 41-42 42-43 43-44 44-50:keyword \
         50-51 51-52:number 52-53 53-54 54-55 55-56 56-57 57-60:property 60-61 \
         61-62:property 62-63 63-64:def 64-65 65-66 66-67 67-68 68-69 69-70 \
         70-71" );
      ( "  async method(one) { return one; }",
        Some 2,
        "0-2 2-7:keyword 7-8 8-14:property 14-15 15-18:def 18-19 19-20 20-21 \
         21-22 22-28:keyword 28-29 29-32:variableName.local 32-33 33-34 34-35"
      );
      ( "  *gen(x) { yield x; }",
        Some 2,
        "0-2 2-3:keyword 3-6:property 6-7 7-8:def 8-9 9-10 10-11 11-12 \
         12-17:keyword 17-18 18-19:variableName.local 19-20 20-21 21-22" );
      ( "  [key]() { return new.target; }",
        Some 2,
        "0-2 2-3 3-6:variable 6-7 7-8 8-9 9-10 10-11 11-12 12-18:keyword 18-19 \
         19-22:keyword 22-23 23-29:keyword 29-30 30-31 31-32" );
      ("}", Some 0, "0-1");
      ( "const expr = class extends Base { constructor(arg) { this.a = arg; } };",
        Some 0,
        "0-5:keyword 5-6 6-10:def 10-11 11-12:operator 12-13 13-18:keyword \
         18-19 19-26:keyword 26-27 27-31:variable 31-32 32-33 33-34 \
         34-45:property 45-46 46-49:def 49-50 50-51 51-52 52-53 53-57:keyword \
         57-58 58-59:property 59-60 60-61:operator 61-62 \
         62-65:variableName.local 65-66 66-67 67-68 68-69 69-70 70-71" );
      ( "const object = {if: 1, a: 'v', 9: true, ['computed']: 0, ...obj};",
        Some 0,
        "0-5:keyword 5-6 6-12:def 12-13 13-14:operator 14-15 15-16 \
         16-18:property 18-19 19-20 20-21:number 21-22 22-23 23-24:property \
         24-25 25-26 26-29:string 29-30 30-31 31-32:number property 32-33 \
         33-34 34-38:atom 38-39 39-40 40-41 41-51:string 51-52 52-53 53-54 \
         54-55:number 55-56 56-57 57-60:meta 60-63:variable 63-64 64-65" );
      ( "const call = f(1,",
        Some 0,
        "0-5:keyword 5-6 6-10:def 10-11 11-12:operator 12-13 13-14:variable \
         14-15 15-16:number 16-17" );
      ("               2,", Some 15, "0-15 15-16:number 16-17");
      ("               3);", Some 15, "0-15 15-16:number 16-17 17-18");
      ("let n =", Some 0, "0-3:keyword 3-4 4-5:def 5-6 6-7:operator");
      ("  1,", Some 4, "0-2 2-3:number 3-4");
      ("    p =", Some 4, "0-4 4-5:def 5-6 6-7:operator");
      ("    n;", Some 4, "0-4 4-5:variable 5-6");
      ("foo(", Some 0, "0-3:variable 3-4");
      ("  obj", Some 2, "0-2 2-5:variable");
      ("    .member(", Some 2, "0-4 4-5 5-11:property 11-12");
      ("      arg));", Some 6, "0-6 6-9:variable 9-10 10-11 11-12");
      ( "function incomplete([x, {y: z}],",
        Some 0,
        "0-8:keyword 8-9 9-19:def 19-20 20-21 21-22:def 22-23 23-24 24-25 \
         25-26:property 26-27 27-28 28-29:def 29-30 30-31 31-32" );
      ("                    b,", Some 20, "0-20 20-21:def 21-22");
      ("                    c) {", Some 20, "0-20 20-21:def 21-22 22-23 23-24");
    ];
  check "types" Javascript.typescript
    [
      ( "declare abstract class Base<T extends Foo = Bar> implements \
         Interface<T> {",
        Some 0,
        "0-7:keyword 7-8 8-16:keyword 16-17 17-22:keyword 22-23 23-27:def \
         27-28:operator 28-29:type 29-30 30-37:keyword 37-38 38-41:type 41-42 \
         42-43:operator 43-44 44-47:type 47-48:operator 48-49 49-59:keyword \
         59-60 60-69:type 69-70:operator 70-71:type 71-72:operator 72-73 73-74"
      );
      ( "  abstract get value(): T;",
        Some 2,
        "0-2 2-10:keyword 10-11 11-14:keyword 14-15 15-20:property 20-21 21-22 \
         22-23 23-24 24-25:type 25-26" );
      ( "  public readonly value2!: T;",
        Some 2,
        "0-2 2-8:keyword 8-9 9-17:keyword 17-18 18-24:property 24-25:operator \
         25-26 26-27 27-28:type 28-29" );
      ( "  private p?: keyof T;",
        Some 2,
        "0-2 2-9:keyword 9-10 10-11:property 11-12:operator 12-13 13-14 \
         14-19:keyword 19-20 20-21:type 21-22" );
      ( "  constructor(public name: string) {}",
        Some 2,
        "0-2 2-13:property 13-14 14-20:keyword 20-21 21-25:def 25-26 26-27 \
         27-33:type 33-34 34-35 35-36 36-37" );
      ("}", Some 0, "0-1");
      ( "interface I<T> extends A, B<T> {",
        Some 0,
        "0-9:keyword 9-10 10-11:def 11-12:operator 12-13:type 13-14:operator \
         14-15 15-22:keyword 22-23 23-24:type 24-25 25-26 26-27:type \
         27-28:operator 28-29:type 29-30:operator 30-31 31-32" );
      ( "  readonly property?: T;",
        Some 2,
        "0-2 2-10:keyword 10-11 11-19:property 19-20:operator 20-21 21-22 \
         22-23:type 23-24" );
      ( "  [i: string]: number;",
        Some 2,
        "0-2 2-3 3-4:variable 4-5 5-6 6-12:type 12-13 13-14 14-15 15-21:type \
         21-22" );
      ( "  (value: string): void;",
        Some 2,
        "0-2 2-3 3-8:def 8-9 9-10 10-16:type 16-17 17-18 18-19 19-23:type 23-24"
      );
      ( "  method<U>(a: U): U;",
        Some 2,
        "0-2 2-8:property 8-9:operator 9-10:type 10-11:operator 11-12 \
         12-13:def 13-14 14-15 15-16:type 16-17 17-18 18-19 19-20:type 20-21" );
      ("}", Some 0, "0-1");
      ( "declare namespace N { export enum E { A = 1, B, C = 3 } }",
        Some 0,
        "0-7:keyword 7-8 8-17:keyword 17-18 18-19:variable 19-20 20-21 21-22 \
         22-28:keyword 28-29 29-33:keyword 33-34 34-35:def 35-36 36-37 37-38 \
         38-39:def 39-40 40-41:operator 41-42 42-43:number 43-44 44-45 \
         45-46:def 46-47 47-48 48-49:def 49-50 50-51:operator 51-52 \
         52-53:number 53-54 54-55 55-56 56-57" );
      ( "module M { export const enum Kind { First, Second } }",
        Some 0,
        "0-6:keyword 6-7 7-8:def 8-9 9-10 10-11 11-17:keyword 17-18 \
         18-23:keyword 23-24 24-28:keyword 28-29 29-33:def 33-34 34-35 35-36 \
         36-41:def 41-42 42-43 43-49:def 49-50 50-51 51-52 52-53" );
      ( "type Item<T> = T extends infer X ? readonly X[] : never;",
        Some 0,
        "0-4:keyword 4-5 5-9:type 9-10:operator 10-11:type 11-12:operator \
         12-13 13-14:operator 14-15 15-16:type 16-17 17-24:keyword 24-25 \
         25-30:keyword 30-31 31-32:type 32-33 33-34:operator 34-35 \
         35-43:keyword 43-44 44-45:type 45-46 46-47 47-48 48-49 49-50 \
         50-55:type 55-56" );
      ( "type RecordT<T> = { [K in keyof T]: T[K] };",
        Some 0,
        "0-4:keyword 4-5 5-12:type 12-13:operator 13-14:type 14-15:operator \
         15-16 16-17:operator 17-18 18-19 19-20 20-21 21-22:variable 22-23 \
         23-25:keyword 25-26 26-31:keyword 31-32 32-33:type 33-34 34-35 35-36 \
         36-37:type 37-38 38-39:type 39-40 40-41 41-42 42-43" );
      ( "type Fn = <T>(a?: T, ...xs: T[]) => T;",
        Some 0,
        "0-4:keyword 4-5 5-7:type 7-8 8-9:operator 9-10 10-11:operator \
         11-12:variable 12-13:operator 13-14 14-15:def 15-16:operator 16-17 \
         17-18 18-19:type 19-20 20-21 21-24:meta 24-26:def 26-27 27-28 \
         28-29:type 29-30 30-31 31-32 32-33 33-35:operator 35-36 \
         36-37:variable 37-38" );
      ( "type Tuple = [number, 'str', true | false, A & B];",
        Some 0,
        "0-4:keyword 4-5 5-10:type 10-11 11-12:operator 12-13 13-14 14-20:type \
         20-21 21-22 22-27:string 27-28 28-29 29-33:atom 33-34 34-35:operator \
         35-36 36-41:atom 41-42 42-43 43-44:type 44-45 45-46:operator 46-47 \
         47-48:type 48-49 49-50" );
      ( "type Event<T> = `changed_${T}`;",
        Some 0,
        "0-4:keyword 4-5 5-10:type 10-11:operator 11-12:type 12-13:operator \
         13-14 14-15:operator 15-16 16-27:string.special 27-28:type \
         28-29:string.special 29-30:string.special 30-31" );
      ( "type Imported = typeof import('m');",
        Some 0,
        "0-4:keyword 4-5 5-13:type 13-14 14-15:operator 15-16 16-22:keyword \
         22-23 23-29:keyword 29-30 30-33:string 33-34 34-35" );
      ( "const cast = obj as Array<Map<string, number>>;",
        Some 0,
        "0-5:keyword 5-6 6-10:def 10-11 11-12:operator 12-13 13-16:variable \
         16-17 17-19:keyword 19-20 20-25:type 25-26:operator 26-29:type \
         29-30:operator 30-36:type 36-37 37-38 38-44:type 44-45:operator \
         45-46:operator 46-47" );
      ( "const test = foo<Foo<Bar>, Buzz>('x')!;",
        Some 0,
        "0-5:keyword 5-6 6-10:def 10-11 11-12:operator 12-13 13-16:variable \
         16-17:operator 17-20:type 20-21:operator 21-24:type 24-25:operator \
         25-26 26-27 27-31:type 31-32:operator 32-33 33-36:string 36-37 \
         37-38:operator 38-39" );
      ( "const instance = new Test<string>(1);",
        Some 0,
        "0-5:keyword 5-6 6-14:def 14-15 15-16:operator 16-17 17-20:keyword \
         20-21 21-25:variable 25-26:operator 26-32:type 32-33:operator 33-34 \
         34-35:number 35-36 36-37" );
      ( "const named = (x: number): number => x + 1;",
        Some 0,
        "0-5:keyword 5-6 6-11:def 11-12 12-13:operator 13-14 14-15 15-16:def \
         16-17 17-18 18-24:type 24-25 25-26 26-27 27-33:variable 33-34 \
         34-36:operator 36-37 37-38:variableName.local 38-39 39-40:operator \
         40-41 41-42:number 42-43" );
      ( "const f = { cb: (x: number) => x, add(x: number): number { return x; \
         } };",
        Some 0,
        "0-5:keyword 5-6 6-7:def 7-8 8-9:operator 9-10 10-11 11-12 \
         12-14:property 14-15 15-16 16-17 17-18:def 18-19 19-20 20-26:type \
         26-27 27-28 28-30:operator 30-31 31-32:variableName.local 32-33 33-34 \
         34-37:property 37-38 38-39:def 39-40 40-41 41-47:type 47-48 48-49 \
         49-50 50-56:type 56-57 57-58 58-59 59-65:keyword 65-66 \
         66-67:variableName.local 67-68 68-69 69-70 70-71 71-72 72-73" );
      ( "function pred(value: unknown): value is { ok: boolean } {",
        Some 0,
        "0-8:keyword 8-9 9-13:def 13-14 14-19:def 19-20 20-21 21-28:type 28-29 \
         29-30 30-31 31-36:variableName.local 36-37 37-39:keyword 39-40 40-41 \
         41-42 42-44:property 44-45 45-46 46-53:type 53-54 54-55 55-56 56-57" );
      ( "  return value != null;",
        Some 2,
        "0-2 2-8:keyword 8-9 9-14:variableName.local 14-15 15-17:operator \
         17-18 18-22:atom 22-23" );
      ("}", Some 0, "0-1");
      ( "function chain(this: Thing, ...args: string[]) {",
        Some 0,
        "0-8:keyword 8-9 9-14:def 14-15 15-19:keyword 19-20 20-21 21-26:type \
         26-27 27-28 28-31:meta 31-35:def 35-36 36-37 37-43:type 43-44 44-45 \
         45-46 46-47 47-48" );
      ( "  const f = (x: string) => (y: number) => x + y;",
        Some 2,
        "0-2 2-7:keyword 7-8 8-9:def 9-10 10-11:operator 11-12 12-13 13-14:def \
         14-15 15-16 16-22:type 22-23 23-24 24-26:operator 26-27 27-28 \
         28-29:def 29-30 30-31 31-37:type 37-38 38-39 39-41:operator 41-42 \
         42-43:variableName.local 43-44 44-45:operator 45-46 \
         46-47:variableName.local 47-48" );
      ( "  return f(this.name)(args.length);",
        Some 2,
        "0-2 2-8:keyword 8-9 9-10:variableName.local 10-11 11-15:keyword 15-16 \
         16-20:property 20-21 21-22 22-26:variableName.local 26-27 \
         27-33:property 33-34 34-35" );
      ("}", Some 0, "0-1");
      ( "const m: Map<",
        Some 0,
        "0-5:keyword 5-6 6-7:def 7-8 8-9 9-12:type 12-13:operator" );
      ("  string,", Some 2, "0-2 2-8:type 8-9");
      ( "  Promise<Array<number>>",
        Some 2,
        "0-2 2-9:type 9-10:operator 10-15:type 15-16:operator 16-22:type \
         22-23:operator 23-24:operator" );
      ( "> = new Map();",
        Some 0,
        "0-1:operator 1-2 2-3:operator 3-4 4-7:keyword 7-8 8-11:variable 11-12 \
         12-13 13-14" );
      ( "const implicit: string |",
        Some 0,
        "0-5:keyword 5-6 6-14:def 14-15 15-16 16-22:type 22-23 23-24:operator"
      );
      ( "  number = 1;",
        Some 6,
        "0-2 2-8:type 8-9 9-10:operator 10-11 11-12:number 12-13" );
    ];
  check "data" Javascript.json
    [
      ( "{ \"name\": \"∀\", \"num\": -2.4e+2, \"array\": [1, 2, null],",
        Some 0,
        "0-1 1-2 2-8:string property 8-9 9-10 10-13:string 13-14 14-15 \
         15-20:string property 20-21 21-22 22-23:operator 23-29:number 29-30 \
         30-31 31-38:string property 38-39 39-40 40-41 41-42:number 42-43 \
         43-44 44-45:number 45-46 46-47 47-51:atom 51-52 52-53" );
      ( "  \"nested\": { \"misc\": true, \"snow\": \"☃\", \"face\": \"🙂\" },",
        Some 1,
        "0-2 2-10:string property 10-11 11-12 12-13 13-14 14-20:string \
         property 20-21 21-22 22-26:atom 26-27 27-28 28-34:string property \
         34-35 35-36 36-39:string 39-40 40-41 41-47:string property 47-48 \
         48-49 49-53:string 53-54 54-55 55-56" );
      ( "  \"escaped\\\"quote\": \"\\\\\",",
        Some 1,
        "0-2 2-18:string property 18-19 19-20 20-24:string 24-25" );
      ( "  42: false, \"@context\": \"example\"",
        Some 1,
        "0-2 2-4:number property 4-5 5-6 6-11:atom 11-12 12-13 13-23:string \
         property 23-24 24-25 25-34:string" );
      ("}", Some 0, "0-1");
      ("// comment still tokenizes", Some 0, "0-26:comment");
      ("/* so", Some 0, "0-5:comment");
      ( "  does this */ { \"extra\": [",
        None,
        "0-14:comment 14-15 15-16 16-17 17-24:string property 24-25 25-26 26-27"
      );
      ( "  { \"unfinished\": 0 }",
        Some 4,
        "0-2 2-3 3-4 4-16:string property 16-17 17-18 18-19:number 19-20 20-21"
      );
    ];
  check "keywords" Javascript.jsonld
    [
      ( "{ \"@context\": { \"@base\": \"http://x\", \"@vocab\": \"http://y\" },",
        Some 0,
        "0-1 1-2 2-12:meta 12-13 13-14 14-15 15-16 16-23:meta 23-24 24-25 \
         25-35:string 35-36 36-37 37-45:meta 45-46 46-47 47-57:string 57-58 \
         58-59 59-60" );
      ( "  \"@id\": \"id\", \"@type\": \"type\", \"@graph\": [ { \"@reverse\": \
         \"one\" } ],",
        Some 1,
        "0-2 2-7:meta 7-8 8-9 9-13:string 13-14 14-15 15-22:meta 22-23 23-24 \
         24-30:string 30-31 31-32 32-40:meta 40-41 41-42 42-43 43-44 44-45 \
         45-46 46-56:meta 56-57 57-58 58-63:string 63-64 64-65 65-66 66-67 \
         67-68" );
      ( "  \"@value\": null, \"@language\": \"en\", \"@container\": \"@set\",",
        Some 1,
        "0-2 2-10:meta 10-11 11-12 12-16:atom 16-17 17-18 18-29:meta 29-30 \
         30-31 31-35:string 35-36 36-37 37-49:meta 49-50 50-51 51-57:meta \
         57-58" );
      ( "  \"@index\": 1, \"@list\": [], \"@set\": {}, \"@notKeyword\": \
         \"opaque\",",
        Some 1,
        "0-2 2-10:meta 10-11 11-12 12-13:number 13-14 14-15 15-22:meta 22-23 \
         23-24 24-25 25-26 26-27 27-28 28-34:meta 34-35 35-36 36-37 37-38 \
         38-39 39-40 40-53:property 53-54 54-55 55-63:string 63-64" );
      ( "  '@id': 'single quote' }",
        Some 1,
        "0-2 2-7:property 7-8 8-9 9-23:string 23-24 24-25" );
    ];
  ()
