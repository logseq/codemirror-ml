(* CodeMirror Commands 6.11.2, test/webtest-commands.ts, commit
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25 (MIT, see LICENSE). *)

open Codemirror_ml_state
open Codemirror_ml_commands.Command_descriptor

type option_ =
  | Dash_word_char
  | Narrow
  | Wrap
  | Rtl
  | Fold of int * int
  | Tall_block of int * int
  | Wide_inline of int
  | Line_style of int * string
  | Triple_line_height

type assertion = { before : string; after : string; options : option_ list }

type case = {
  suite : string;
  title : string;
  commands : t list;
  assertions : assertion list;
}

let assertion ?(options = []) before after = { before; after; options }

let direct suite command =
  List.map (fun (title, assertion) ->
      { suite; title; commands = [ command ]; assertions = [ assertion ] })

let sequence suite title commands assertion =
  { suite; title; commands; assertions = [ assertion ] }

let wrap = [ Narrow; Wrap ]
let tall_block = [ Tall_block (4, 13) ]
let tall_blocks = [ Tall_block (4, 7); Tall_block (8, 13) ]

let cases =
  direct "cursorSubwordForward" CursorSubwordForward
    [
      ( "stops at first camelcase boundary",
        assertion "|CamelCaseWord" "Camel|CaseWord" );
      ( "stops at inner camelcase boundary",
        assertion "Camel|CaseWord" "CamelCase|Word" );
      ( "stops at last camelcase boundary",
        assertion "CamelCase|Word" "CamelCaseWord|" );
      ( "treats ranges of capitals as a single word",
        assertion "Eat|CSSToken" "EatCSS|Token" );
      ("stops at the end of word", assertion "o|kay." "okay|.");
      ("stops before underscores", assertion "|snake_case" "snake|_case");
      ("stops after underscores", assertion "snake|_case" "snake_|case");
      ( "stops before dashes",
        assertion ~options:[ Dash_word_char ] "|kebab-case" "kebab|-case" );
      ( "stops after dashes",
        assertion ~options:[ Dash_word_char ] "kebab|-case" "kebab-|case" );
      ( "stops on dashes at end of word",
        assertion ~options:[ Dash_word_char ] "one|--.." "one--|.." );
    ]
  @ [
      {
        suite = "cursorSubwordForward";
        title = "stops on CJK word boundaries";
        commands = [ CursorSubwordForward ];
        assertions =
          [
            assertion "|马在路上小跑着。" "马|在路上小跑着。";
            assertion "马|在路上小跑着。" "马在|路上小跑着。";
            assertion "马在|路上小跑着。" "马在路上|小跑着。";
          ];
      };
    ]
  @ direct "cursorSubwordBackward" CursorSubwordBackward
      [
        ( "stops at camelcase boundary",
          assertion "CamelCaseWord|" "CamelCase|Word" );
        ( "stops at last camelcase boundary",
          assertion "Camel|CaseWord" "|CamelCaseWord" );
        ( "treats ranges of capitals as a single word",
          assertion "EatCSS|Token" "Eat|CSSToken" );
        ("stops at the end of word", assertion ".o|kay" ".|okay");
        ("stops before underscores", assertion "snake_case|" "snake_|case");
        ("stops after underscores", assertion "snake_|case" "snake|_case");
        ( "stops before dashes",
          assertion ~options:[ Dash_word_char ] "kebab-case|" "kebab-|case" );
        ( "stops after dashes",
          assertion ~options:[ Dash_word_char ] "kebab--|case" "kebab|--case" );
        ( "stops on dashes at end of word",
          assertion ~options:[ Dash_word_char ] "..--one|" "..--|one" );
      ]
  @ [
      {
        suite = "cursorSubwordBackward";
        title = "stops on CJK word boundaries";
        commands = [ CursorSubwordBackward ];
        assertions =
          [
            assertion "马在路上小跑着|。" "马在路上小跑|着。";
            assertion "马在路上小跑|着。" "马在路上|小跑着。";
            assertion "马在路上|小跑着。" "马在|路上小跑着。";
          ];
      };
    ]
  @ direct "cursorLineDown" CursorLineDown
      [
        ("can move to the next line", assertion "on|e\ntwo" "one\ntw|o");
        ("can move to a shorter line", assertion "on|e\nt" "one\nt|");
        ("goes to the end on last line", assertion "on|e" "one|");
        ( "can move in a wrapped line",
          assertion ~options:wrap "da|ndelion dandelion dandelion"
            "dandelion da|ndelion dandelion" );
        ( "isn't affected by folded lines",
          assertion
            ~options:[ Fold (5, 26) ]
            "on|e two\nthree four\nfive six\nseven eight"
            "one two\nthree four\nfive six\nse|ven eight" );
        ( "skips block widgets",
          assertion ~options:tall_block "on|e\ntwo\nthree\nfour"
            "one\ntwo\nthree\nfo|ur" );
        ( "skips multiple block widgets",
          assertion ~options:tall_blocks "on|e\ntwo\nthree\nfour"
            "one\ntwo\nthree\nfo|ur" );
        ( "skips inline widgets on their own line",
          assertion ~options:[ Wide_inline 10; Wrap ] "a|aaaaaaaaa\nbc"
            "aaaaaaaaaa\nb|c" );
        ( "can escape lines with padding",
          assertion
            ~options:[ Line_style (2, "padding-bottom: 30px 0") ]
            "a\n|b\nc" "a\nb\n|c" );
        ( "can move in a wrapped line with large line height",
          assertion
            ~options:(Triple_line_height :: wrap)
            "da|ndelion dandelion dandelion" "dandelion da|ndelion dandelion" );
      ]
  @ [
      sequence "cursorLineDown" "keeps a colum pos across a shorter line"
        [ CursorLineDown; CursorLineDown ]
        (assertion "on|e\nt\nthree" "one\nt\nth|ree");
      sequence "cursorLineDown" "keeps assoc when moving through wrapped text"
        [ CursorLineDown; CursorLineDown ]
        (assertion ~options:wrap "|dandelion dandelion dandelion"
           "dandelion dandelion |dandelion");
    ]
  @ direct "cursorLineUp" CursorLineUp
      [
        ("can move to the previous line", assertion "one\ntwo|" "one|\ntwo");
        ("can move to a shorter line", assertion "o\ntwo|" "o|\ntwo");
        ("goes to the start on first line", assertion "on|e" "|one");
        ( "can move in a wrapped line",
          assertion ~options:wrap "dandelion dandel|ion dandelion"
            "dandel|ion dandelion dandelion" );
        ( "isn't affected by folded lines",
          assertion
            ~options:[ Fold (5, 26) ]
            "one two\nthree four\nfive six\ns|even eight"
            "o|ne two\nthree four\nfive six\nseven eight" );
        ( "skips block widgets",
          assertion ~options:tall_block "one\ntwo\nthree\n|four"
            "|one\ntwo\nthree\nfour" );
        ( "skips multiple block widgets",
          assertion ~options:tall_blocks "one\ntwo\nthree\nfo|ur"
            "on|e\ntwo\nthree\nfour" );
        ( "can escape lines with padding",
          assertion
            ~options:[ Line_style (2, "padding-top: 30px 0") ]
            "a\nb|\nc" "a|\nb\nc" );
      ]
  @ [
      sequence "cursorLineUp" "keeps a colum pos across a shorter line"
        [ CursorLineUp; CursorLineUp ]
        (assertion "one\nt\nthr|ee" "one|\nt\nthree");
    ]
  @ direct "selectLineDown" SelectLineDown
      [
        ( "selects to the next line",
          assertion "|one\ntwo\nthree" "<one\n>two\nthree" );
        ( "keeps the horizontal position",
          assertion "on|e\ntwo\nthree" "on<e\ntw>o\nthree" );
        ( "moves to the end of doc when moving beyond the last line",
          assertion "one\nt|wo" "one\nt<wo>" );
      ]
  @ [
      sequence "selectLineDown" "keeps a colum pos across a shorter line"
        [ SelectLineDown; SelectLineDown ]
        (assertion "on|e\nt\nthree" "on<e\nt\nth>ree");
      sequence "selectLineDown" "clears goal column when hitting the end of doc"
        [ SelectLineDown; SelectLineUp ]
        (assertion "one\ntwo\nth|ree" "one\ntwo<\nth>ree");
      sequence "selectLineDown" "preserves assoc in wrapped text"
        [ SelectLineDown; SelectLineDown ]
        (assertion ~options:wrap "|dandelion dandelion dandelion"
           "<dandelion dandelion >dandelion");
    ]
  @ direct "selectLineUp" SelectLineUp
      [
        ( "selects to the previous line",
          assertion "one\ntwo\n|three" "one\n<two\n>three" );
        ( "keeps the horizontal position",
          assertion "one\ntwo\nt|hree" "one\nt<wo\nt>hree" );
        ( "moves to the start of doc when moving beyond the first line",
          assertion "on|e\ntwo" "<on>e\ntwo" );
      ]
  @ [
      sequence "selectLineUp" "keeps a colum pos across a shorter line"
        [ SelectLineUp; SelectLineUp ]
        (assertion "one\nt\nthr|ee" "one<\nt\nthr>ee");
      sequence "selectLineUp" "clears goal column when hitting the start of doc"
        [ SelectLineUp; SelectLineDown ]
        (assertion "on|e\ntwo\nthree" "on<e\n>two\nthree");
    ]
  @ direct "selectCharLeft" SelectCharLeft
      [
        ("selects backwards left-to-right text", assertion "ab|cd" "a<b>cd");
        ( "selects forward in right-to-left text",
          assertion ~options:[ Rtl ] "ال|شفرة" "ال<ش>فرة" );
        ( "expands the start of an undirectional selection",
          assertion "a<bc>d" "<abc>d" );
      ]
  @ direct "selectCharRight" SelectCharRight
      [
        ( "expands the end of an undirectional selection",
          assertion "a<bc>d" "a<bcd>" );
      ]

let state assertion =
  let units = Utf16.to_code_units (Utf16.of_utf8 assertion.before) in
  let pos = ref 0 and ranges = ref [] and start = ref 0 in
  Array.iter
    (function
      | 124 -> ranges := Selection_range.cursor !pos :: !ranges
      | 60 -> start := !pos
      | 62 ->
          ranges := Selection_range.undirectional ~from:!start !pos :: !ranges
      | unit ->
          units.(!pos) <- unit;
          incr pos)
    units;
  let selection = Editor_selection.create (List.rev !ranges) in
  let open Editor_state.Language_data in
  let word_chars =
    Facet.of_ Editor_state.language_data (fun _ _ _ ->
        [ [ Value (word_chars, Utf16.of_utf8 "-") ] ])
  in
  let doc = Change_set.String (Utf16.of_code_units (Array.sub units 0 !pos)) in
  let extensions =
    Facet.of_ Editor_state.allow_multiple_selections true
    :: List.filter_map
         (function Dash_word_char -> Some word_chars | _ -> None)
         assertion.options
  in
  Editor_state.create ~doc ~selection
    ~extensions:(Extension.group extensions)
    ()

let selection_string state =
  let doc = Text.to_string (Editor_state.doc state) in
  let length = Utf16.length doc in
  let parts, pos =
    List.fold_left
      (fun (parts, pos) range ->
        let from = Selection_range.from range
        and to_ = Selection_range.to_ range in
        let prefix = Utf16.sub doc pos (from - pos) in
        let parts =
          if from = to_ then Utf16.of_utf8 "|" :: prefix :: parts
          else
            Utf16.of_utf8 ">"
            :: Utf16.sub doc from (to_ - from)
            :: Utf16.of_utf8 "<" :: prefix :: parts
        in
        (parts, to_))
      ([], 0)
      (Editor_selection.ranges (Editor_state.selection state))
  in
  Utf16.concat (List.rev (Utf16.sub doc pos (length - pos) :: parts))
  |> Utf16.to_utf8
