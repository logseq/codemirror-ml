(* Captured from Legacy Modes 6.5.5 with Streamparser 6.0.0. *)
open Legacy_fixture

let lines =
  [
    {
      input = "Section \"demo\"";
      indents = [ ("", Some 0); ("SectionEnd", Some 0) ];
      tokens = [ (0, 7, Some "keyword"); (7, 8, None); (8, 14, Some "string") ];
    };
    {
      input = "\009Function Run";
      indents =
        [
          ("", Some 2);
          ("SectionEnd", Some 0);
          ("FunctionEnd SectionEnd", Some 0);
        ];
      tokens =
        [
          (0, 9, Some "keyword");
          (9, 10, None);
          (10, 11, None);
          (11, 12, None);
          (12, 13, None);
        ];
    };
    {
      input = "!ifdef TEST";
      indents =
        [
          ("", Some 6);
          ("!else", Some 2);
          ("!endif", Some 2);
          ("${GetSize}", Some 2);
        ];
      tokens =
        [
          (0, 6, Some "keyword");
          (6, 7, None);
          (7, 8, None);
          (8, 9, None);
          (9, 10, None);
          (10, 11, None);
        ];
    };
    {
      input = "!ELSE";
      indents = [ ("", Some 2); ("!else", Some 6); ("!endif", Some 6) ];
      tokens = [ (0, 5, Some "keyword") ];
    };
    {
      input = "${If} $0 == \"ok\"";
      indents = [ ("", Some 6); ("${EndIf}", Some 6); ("${GetSize}", Some 2) ];
      tokens =
        [
          (0, 5, Some "variable-2");
          (5, 6, None);
          (6, 8, Some "variable");
          (8, 9, None);
          (9, 11, Some "operator");
          (11, 12, None);
          (12, 16, Some "string");
        ];
    };
    {
      input = "${EndIf}";
      indents = [ ("", Some 2); ("${EndIf}", Some 2); ("${GetSize}", Some 6) ];
      tokens = [ (0, 8, Some "variable-2") ];
    };
    {
      input = "${GetFileName} $x ${SW_SHOW}";
      indents =
        [
          ("", Some 2);
          ("${GetSize}", Some 2);
          ("FunctionEnd SectionEnd", Some 6);
        ];
      tokens =
        [
          (0, 14, Some "variable-2");
          (14, 15, None);
          (15, 17, Some "variable");
          (17, 18, None);
          (18, 28, Some "variableName constant");
        ];
    };
    {
      input = "!macro one";
      indents = [];
      tokens =
        [
          (0, 6, Some "keyword");
          (6, 7, None);
          (7, 8, None);
          (8, 9, None);
          (9, 10, None);
        ];
    };
    { input = "!macroend"; indents = []; tokens = [ (0, 9, Some "keyword") ] };
    {
      input = "  detailprint \"value\"";
      indents = [];
      tokens =
        [ (0, 13, Some "keyword"); (13, 14, None); (14, 21, Some "string") ];
    };
    {
      input = "Var Thing";
      indents = [];
      tokens =
        [
          (0, 3, Some "keyword");
          (3, 4, None);
          (4, 5, None);
          (5, 6, None);
          (6, 7, None);
          (7, 8, None);
          (8, 9, None);
        ];
    };
    {
      input = "SetOverwrite ifnewer";
      indents = [];
      tokens =
        [ (0, 12, Some "keyword"); (12, 13, None); (13, 20, Some "builtin") ];
    };
    {
      input = "HKLM64 HKCU READONLY Win8.1 zlib";
      indents = [];
      tokens =
        [
          (0, 6, Some "atom");
          (6, 7, None);
          (7, 11, Some "atom");
          (11, 12, None);
          (12, 20, Some "atom");
          (20, 21, None);
          (21, 25, Some "builtin");
          (25, 26, None);
          (26, 28, Some "number");
          (28, 32, Some "builtin");
        ];
    };
    {
      input = "-0x1f 0o17 0b1 12a3";
      indents = [];
      tokens =
        [
          (0, 5, Some "number");
          (5, 6, None);
          (6, 10, Some "number");
          (10, 11, None);
          (11, 14, Some "number");
          (14, 15, None);
          (15, 19, Some "number");
        ];
    };
    {
      input = "'a' `b` \"c\\\"";
      indents = [];
      tokens =
        [
          (0, 3, Some "string");
          (3, 4, None);
          (4, 7, Some "string");
          (7, 8, None);
          (8, 12, Some "string");
        ];
    };
    {
      input =
        "${MementoSectionEnd} ${GetDrives} ${ConfigRead} ${AtMostWin7} \
         ${WordReplace}";
      indents = [];
      tokens =
        [
          (0, 20, Some "variable-2");
          (20, 21, None);
          (21, 33, Some "variable-2");
          (33, 34, None);
          (34, 47, Some "variable-2");
          (47, 48, None);
          (48, 61, Some "variable");
          (61, 62, None);
          (62, 76, Some "keyword");
        ];
    };
    {
      input =
        "${RunningX64} ${EnableX64FSRedirection} ${custom.example} $(Name)";
      indents = [];
      tokens =
        [
          (0, 13, Some "variable");
          (13, 14, None);
          (14, 39, Some "keyword");
          (39, 40, None);
          (40, 57, Some "variableName constant");
          (57, 58, None);
          (58, 65, Some "atom");
        ];
    };
    {
      input = "$R0 $test.name ; inline comment";
      indents = [];
      tokens =
        [
          (0, 3, Some "variable");
          (3, 4, None);
          (4, 14, Some "variable");
          (14, 15, None);
          (15, 31, Some "comment");
        ];
    };
    {
      input = "/* multiline";
      indents = [];
      tokens = [ (0, 2, Some "comment"); (2, 12, Some "comment") ];
    };
    { input = ""; indents = []; tokens = [] };
    {
      input = "end */ # trailing";
      indents = [];
      tokens = [ (0, 6, Some "comment"); (6, 7, None); (7, 17, Some "comment") ];
    };
    {
      input = "Plugin::Call arg";
      indents = [];
      tokens =
        [
          (0, 1, None);
          (1, 2, None);
          (2, 3, None);
          (3, 4, None);
          (4, 5, None);
          (5, 6, None);
          (6, 7, None);
          (7, 8, None);
          (8, 12, Some "keyword");
          (12, 13, None);
          (13, 14, None);
          (14, 15, None);
          (15, 16, None);
        ];
    };
    {
      input = "before DetailPrint \"match relative to cursor\"";
      indents = [];
      tokens =
        [
          (0, 1, None);
          (1, 2, None);
          (2, 3, None);
          (3, 4, None);
          (4, 5, None);
          (5, 6, None);
          (6, 18, Some "keyword");
          (18, 19, None);
          (19, 45, Some "string");
        ];
    };
    {
      input = "FunctionEnd";
      indents =
        [ ("", Some 0); ("!endif", Some 0); ("FunctionEnd SectionEnd", Some 0) ];
      tokens = [ (0, 11, Some "keyword") ];
    };
    {
      input = "SectionEnd";
      indents = [ ("", Some 0); ("SectionEnd", Some 0) ];
      tokens = [ (0, 10, Some "keyword") ];
    };
  ]
