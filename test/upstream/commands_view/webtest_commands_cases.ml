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

let case suite title commands assertions = { suite; title; commands; assertions }
let wrap = [ Narrow; Wrap ]
let tall_block = [ Tall_block (4, 13) ]
let tall_blocks = [ Tall_block (4, 7); Tall_block (8, 13) ]

let cases =
  [
    (28, case "cursorSubwordForward" "stops at first camelcase boundary" [ CursorSubwordForward ]
       [ assertion "|CamelCaseWord" "Camel|CaseWord" ]);
    (31, case "cursorSubwordForward" "stops at inner camelcase boundary" [ CursorSubwordForward ]
       [ assertion "Camel|CaseWord" "CamelCase|Word" ]);
    (34, case "cursorSubwordForward" "stops at last camelcase boundary" [ CursorSubwordForward ]
       [ assertion "CamelCase|Word" "CamelCaseWord|" ]);
    (37, case "cursorSubwordForward" "treats ranges of capitals as a single word" [ CursorSubwordForward ]
       [ assertion "Eat|CSSToken" "EatCSS|Token" ]);
    (40, case "cursorSubwordForward" "stops at the end of word" [ CursorSubwordForward ]
       [ assertion "o|kay." "okay|." ]);
    (43, case "cursorSubwordForward" "stops before underscores" [ CursorSubwordForward ]
       [ assertion "|snake_case" "snake|_case" ]);
    (46, case "cursorSubwordForward" "stops after underscores" [ CursorSubwordForward ]
       [ assertion "snake|_case" "snake_|case" ]);
    (49, case "cursorSubwordForward" "stops before dashes" [ CursorSubwordForward ]
       [ assertion ~options:[ Dash_word_char ] "|kebab-case" "kebab|-case" ]);
    (52, case "cursorSubwordForward" "stops after dashes" [ CursorSubwordForward ]
       [ assertion ~options:[ Dash_word_char ] "kebab|-case" "kebab-|case" ]);
    (55, case "cursorSubwordForward" "stops on dashes at end of word" [ CursorSubwordForward ]
       [ assertion ~options:[ Dash_word_char ] "one|--.." "one--|.." ]);
    (59, case "cursorSubwordForward" "stops on CJK word boundaries" [ CursorSubwordForward ]
       [ assertion "|马在路上小跑着。" "马|在路上小跑着。";
            assertion "马|在路上小跑着。" "马在|路上小跑着。";
            assertion "马在|路上小跑着。" "马在路上|小跑着。" ]);
    (68, case "cursorSubwordBackward" "stops at camelcase boundary" [ CursorSubwordBackward ]
       [ assertion "CamelCaseWord|" "CamelCase|Word" ]);
    (71, case "cursorSubwordBackward" "stops at last camelcase boundary" [ CursorSubwordBackward ]
       [ assertion "Camel|CaseWord" "|CamelCaseWord" ]);
    (74, case "cursorSubwordBackward" "treats ranges of capitals as a single word" [ CursorSubwordBackward ]
       [ assertion "EatCSS|Token" "Eat|CSSToken" ]);
    (77, case "cursorSubwordBackward" "stops at the end of word" [ CursorSubwordBackward ]
       [ assertion ".o|kay" ".|okay" ]);
    (80, case "cursorSubwordBackward" "stops before underscores" [ CursorSubwordBackward ]
       [ assertion "snake_case|" "snake_|case" ]);
    (83, case "cursorSubwordBackward" "stops after underscores" [ CursorSubwordBackward ]
       [ assertion "snake_|case" "snake|_case" ]);
    (86, case "cursorSubwordBackward" "stops before dashes" [ CursorSubwordBackward ]
       [ assertion ~options:[ Dash_word_char ] "kebab-case|" "kebab-|case" ]);
    (89, case "cursorSubwordBackward" "stops after dashes" [ CursorSubwordBackward ]
       [ assertion ~options:[ Dash_word_char ] "kebab--|case" "kebab|--case" ]);
    (92, case "cursorSubwordBackward" "stops on dashes at end of word" [ CursorSubwordBackward ]
       [ assertion ~options:[ Dash_word_char ] "..--one|" "..--|one" ]);
    (96, case "cursorSubwordBackward" "stops on CJK word boundaries" [ CursorSubwordBackward ]
       [ assertion "马在路上小跑着|。" "马在路上小跑|着。";
            assertion "马在路上小跑|着。" "马在路上|小跑着。";
            assertion "马在路上|小跑着。" "马在|路上小跑着。" ]);
    (109, case "cursorLineDown" "can move to the next line" [ CursorLineDown ]
       [ assertion "on|e\ntwo" "one\ntw|o" ]);
    (113, case "cursorLineDown" "can move to a shorter line" [ CursorLineDown ]
       [ assertion "on|e\nt" "one\nt|" ]);
    (117, case "cursorLineDown" "goes to the end on last line" [ CursorLineDown ]
       [ assertion "on|e" "one|" ]);
    (121, case "cursorLineDown" "keeps a colum pos across a shorter line" [ CursorLineDown; CursorLineDown ]
       [ assertion "on|e\nt\nthree" "one\nt\nth|ree" ]);
    (125, case "cursorLineDown" "can move in a wrapped line" [ CursorLineDown ]
       [ assertion ~options:wrap
           "da|ndelion dandelion dandelion" "dandelion da|ndelion dandelion" ]);
    (130, case "cursorLineDown" "isn't affected by folded lines" [ CursorLineDown ]
       [ assertion ~options:[ Fold (5, 26) ]
           "on|e two\nthree four\nfive six\nseven eight" "one two\nthree four\nfive six\nse|ven eight" ]);
    (137, case "cursorLineDown" "skips block widgets" [ CursorLineDown ]
       [ assertion ~options:tall_block "on|e\ntwo\nthree\nfour" "one\ntwo\nthree\nfo|ur" ]);
    (144, case "cursorLineDown" "skips multiple block widgets" [ CursorLineDown ]
       [ assertion ~options:tall_blocks "on|e\ntwo\nthree\nfour" "one\ntwo\nthree\nfo|ur" ]);
    (154, case "cursorLineDown" "skips inline widgets on their own line" [ CursorLineDown ]
       [ assertion ~options:[ Wide_inline 10; Wrap ]
           "a|aaaaaaaaa\nbc" "aaaaaaaaaa\nb|c" ]);
    (170, case "cursorLineDown" "can escape lines with padding" [ CursorLineDown ]
       [ assertion ~options:[ Line_style (2, "padding-bottom: 30px 0") ]
           "a\n|b\nc" "a\nb\n|c" ]);
    (177, case "cursorLineDown" "can move in a wrapped line with large line height" [ CursorLineDown ]
       [ assertion ~options:(Triple_line_height :: wrap)
           "da|ndelion dandelion dandelion" "dandelion da|ndelion dandelion" ]);
    (184, case "cursorLineDown" "keeps assoc when moving through wrapped text" [ CursorLineDown; CursorLineDown ]
       [ assertion ~options:wrap "|dandelion dandelion dandelion" "dandelion dandelion |dandelion" ]);
    (191, case "cursorLineUp" "can move to the previous line" [ CursorLineUp ]
       [ assertion "one\ntwo|" "one|\ntwo" ]);
    (195, case "cursorLineUp" "can move to a shorter line" [ CursorLineUp ]
       [ assertion "o\ntwo|" "o|\ntwo" ]);
    (199, case "cursorLineUp" "goes to the start on first line" [ CursorLineUp ]
       [ assertion "on|e" "|one" ]);
    (203, case "cursorLineUp" "keeps a colum pos across a shorter line" [ CursorLineUp; CursorLineUp ]
       [ assertion "one\nt\nthr|ee" "one|\nt\nthree" ]);
    (207, case "cursorLineUp" "can move in a wrapped line" [ CursorLineUp ]
       [ assertion ~options:wrap
           "dandelion dandel|ion dandelion" "dandel|ion dandelion dandelion" ]);
    (212, case "cursorLineUp" "isn't affected by folded lines" [ CursorLineUp ]
       [ assertion ~options:[ Fold (5, 26) ]
           "one two\nthree four\nfive six\ns|even eight" "o|ne two\nthree four\nfive six\nseven eight" ]);
    (219, case "cursorLineUp" "skips block widgets" [ CursorLineUp ]
       [ assertion ~options:tall_block "one\ntwo\nthree\n|four" "|one\ntwo\nthree\nfour" ]);
    (226, case "cursorLineUp" "skips multiple block widgets" [ CursorLineUp ]
       [ assertion ~options:tall_blocks "one\ntwo\nthree\nfo|ur" "on|e\ntwo\nthree\nfour" ]);
    (236, case "cursorLineUp" "can escape lines with padding" [ CursorLineUp ]
       [ assertion ~options:[ Line_style (2, "padding-top: 30px 0") ]
           "a\nb|\nc" "a|\nb\nc" ]);
    (245, case "selectLineDown" "selects to the next line" [ SelectLineDown ]
       [ assertion "|one\ntwo\nthree" "<one\n>two\nthree" ]);
    (249, case "selectLineDown" "keeps the horizontal position" [ SelectLineDown ]
       [ assertion "on|e\ntwo\nthree" "on<e\ntw>o\nthree" ]);
    (253, case "selectLineDown" "keeps a colum pos across a shorter line" [ SelectLineDown; SelectLineDown ]
       [ assertion "on|e\nt\nthree" "on<e\nt\nth>ree" ]);
    (257, case "selectLineDown" "moves to the end of doc when moving beyond the last line" [ SelectLineDown ]
       [ assertion "one\nt|wo" "one\nt<wo>" ]);
    (261, case "selectLineDown" "clears goal column when hitting the end of doc" [ SelectLineDown; SelectLineUp ]
       [ assertion "one\ntwo\nth|ree" "one\ntwo<\nth>ree" ]);
    (265, case "selectLineDown" "preserves assoc in wrapped text" [ SelectLineDown; SelectLineDown ]
       [ assertion ~options:wrap "|dandelion dandelion dandelion" "<dandelion dandelion >dandelion" ]);
    (272, case "selectLineUp" "selects to the previous line" [ SelectLineUp ]
       [ assertion "one\ntwo\n|three" "one\n<two\n>three" ]);
    (276, case "selectLineUp" "keeps the horizontal position" [ SelectLineUp ]
       [ assertion "one\ntwo\nt|hree" "one\nt<wo\nt>hree" ]);
    (280, case "selectLineUp" "keeps a colum pos across a shorter line" [ SelectLineUp; SelectLineUp ]
       [ assertion "one\nt\nthr|ee" "one<\nt\nthr>ee" ]);
    (284, case "selectLineUp" "moves to the start of doc when moving beyond the first line" [ SelectLineUp ]
       [ assertion "on|e\ntwo" "<on>e\ntwo" ]);
    (288, case "selectLineUp" "clears goal column when hitting the start of doc" [ SelectLineUp; SelectLineDown ]
       [ assertion "on|e\ntwo\nthree" "on<e\n>two\nthree" ]);
    (294, case "selectCharLeft" "selects backwards left-to-right text" [ SelectCharLeft ]
       [ assertion "ab|cd" "a<b>cd" ]);
    (298, case "selectCharLeft" "selects forward in right-to-left text" [ SelectCharLeft ]
       [ assertion ~options:[ Rtl ] "ال|شفرة" "ال<ش>فرة" ]);
    (302, case "selectCharLeft" "expands the start of an undirectional selection" [ SelectCharLeft ]
       [ assertion "a<bc>d" "<abc>d" ]);
    (308, case "selectCharRight" "expands the end of an undirectional selection" [ SelectCharRight ]
       [ assertion "a<bc>d" "a<bcd>" ]);
  ]

let state assertion =
  let units = Utf16.to_code_units (Utf16.of_utf8 assertion.before) in
  let pos = ref 0 and ranges = ref [] and start = ref 0 in
  Array.iter
    (function
      | 124 -> ranges := Selection_range.cursor !pos :: !ranges
      | 60 -> start := !pos
      | 62 -> ranges := Selection_range.undirectional ~from:!start !pos :: !ranges
      | unit -> units.(!pos) <- unit; incr pos)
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
    :: List.filter_map (function Dash_word_char -> Some word_chars | _ -> None) assertion.options
  in
  Editor_state.create ~doc ~selection ~extensions:(Extension.group extensions) ()

let selection_string state =
  let doc = Text.to_string (Editor_state.doc state) in
  let length = Utf16.length doc in
  let parts, pos =
    List.fold_left
      (fun (parts, pos) range ->
        let from = Selection_range.from range and to_ = Selection_range.to_ range in
        let prefix = Utf16.sub doc pos (from - pos) in
        let parts =
          if from = to_ then Utf16.of_utf8 "|" :: prefix :: parts
          else Utf16.of_utf8 ">" :: Utf16.sub doc from (to_ - from)
               :: Utf16.of_utf8 "<" :: prefix :: parts
        in
        (parts, to_))
      ([], 0) (Editor_selection.ranges (Editor_state.selection state))
  in
  Utf16.concat (List.rev (Utf16.sub doc pos (length - pos) :: parts)) |> Utf16.to_utf8
