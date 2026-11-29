(* Token traces from Legacy Modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Mode = Codemirror_ml_legacy_modes.Mode

type line = Mode.Text.t * string

type fixture = {
  name : string;
  prefix : line list;
  main : line list;
  fork : line list;
  line_comment : string option;
  autocomplete : string list option;
}

let text = Mode.text

let units codes =
  match Mode.Text.of_code_units codes with
  | Ok text -> text
  | Error _ -> invalid_arg "fixture code units"

let diff =
  [
    {
      name = "diff";
      prefix = [];
      main =
        [
          (text "diff --git a/x b/x", "0-18:_");
          (text "@@ -1 +1 @@   ", "0-11:meta 11-14:error meta");
          (text "+🦥\t", "0-3:inserted 3-4:error inserted");
          (text "-old", "0-4:deleted");
          (text "+", "0-1:inserted");
          (text "plain  ", "0-5:_ 5-7:error");
          (text " ", "0-1:error");
          (text "\t \t", "0-3:error");
          (text " ", "0-1:_");
          (text " line ", "0-6:_");
          (text "", "");
          (text "+x \r", "0-4:inserted");
          (text "-x\r ", "0-3:deleted 3-4:error deleted");
          (units [| 55296; 32; 32 |], "0-1:_ 1-3:error");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
  ]

let asciiarmor =
  [
    {
      name = "asciiarmor";
      prefix =
        [
          (text " \t", "0-2:_");
          (text "garbage", "0-7:error");
          (text "-----BEGIN PGP 🦥----- \t", "0-24:tag");
          (text "Version: tool", "0-8:atom 8-13:string");
          (text "Comment:", "0-8:atom");
        ];
      main =
        [
          (text "Next header", "0-11:string");
          (text "YWJjL/+= !", "0-10:error");
          (text "-----END WRONG-----", "0-19:error");
          (text "-----END PGP 🦥-----", "0-20:tag");
          (text "  ", "0-2:_");
          (text "-----BEGIN PGP-----", "0-19:error");
        ];
      fork =
        [
          (text "continued", "0-9:string");
          (text "Key2: value", "0-5:atom 5-11:string");
          (text "", "");
          (text "a?b", "0-1:_ 1-2:error 2-3:_");
          (text "-----END PGP 🦥-----", "0-20:tag");
          (text "trailing", "0-8:error");
        ];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "asciiarmor";
      prefix = [ (text "-----BEGIN -----", "0-16:tag"); (text " ", "0-1:_") ];
      main = [ (text "", ""); (text "-----END -----", "0-14:tag") ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "asciiarmor";
      prefix = [ (text "-----BEGIN X-----", "0-17:tag") ];
      main =
        [
          (text "", "");
          (text "-----END -----", "0-14:error");
          (text "-----END X-----", "0-15:tag");
        ];
      fork =
        [
          (text "not a header", "0-12:error");
          (text "TWFu", "0-4:_");
          (text "-----END X-----", "0-15:tag");
        ];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "asciiarmor";
      prefix = [ (text "-----BEGIN A-----B-----", "0-23:tag") ];
      main =
        [
          (text "", "");
          (text "-----END A-----", "0-15:error");
          (text "-----END A-----B-----", "0-21:tag");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "asciiarmor";
      prefix =
        [
          ( units
              [|
                45;
                45;
                45;
                45;
                45;
                66;
                69;
                71;
                73;
                78;
                32;
                55296;
                45;
                45;
                45;
                45;
                45;
              |],
            "0-17:tag" );
        ];
      main =
        [
          (text "", "");
          ( units
              [|
                45; 45; 45; 45; 45; 69; 78; 68; 32; 55297; 45; 45; 45; 45; 45;
              |],
            "0-15:error" );
          ( units
              [|
                45; 45; 45; 45; 45; 69; 78; 68; 32; 55296; 45; 45; 45; 45; 45;
              |],
            "0-15:tag" );
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
  ]

let properties =
  [
    {
      name = "properties";
      prefix = [];
      main =
        [
          (text " # heading", "0-10:comment");
          (text "\t! comment", "0-10:comment");
          (text "; INI comment", "0-13:comment");
          (text "[section] x=y", "0-9:header 9-11:def 11-12:_ 12-13:quote");
          ( text "[missing",
            "0-1:header 1-2:def 2-3:def 3-4:def 4-5:def 5-6:def 6-7:def 7-8:def"
          );
          ( text "  key = a:b =c",
            "0-3:def 3-4:def 4-5:def 5-6:def 6-7:_ 7-8:quote 8-9:quote 9-10:_ \
             10-11:quote 11-12:quote 12-13:_ 13-14:quote" );
          (text "blank\\", "0-1:def 1-2:def 2-3:def 3-4:def 4-5:def 5-6:def");
          (text "a\\:b", "0-1:def 1-2:def 2-3:_ 3-4:quote");
          (text "💾:値", "0-1:def 1-2:def 2-3:_ 3-4:quote");
          (text " \t", "0-2:def");
          (text "", "");
          (text "#😺", "0-3:comment");
          (units [| 120; 61; 55296 |], "0-1:def 1-2:_ 2-3:quote");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "properties";
      prefix =
        [
          ( text "continued=v\\",
            "0-1:def 1-2:def 2-3:def 3-4:def 4-5:def 5-6:def 6-7:def 7-8:def \
             8-9:def 9-10:_ 10-11:quote 11-12:quote" );
        ];
      main =
        [
          ( text "  value\\",
            "0-3:quote 3-4:quote 4-5:quote 5-6:quote 6-7:quote 7-8:quote" );
          (text "", "");
          (text "\tmore", "0-2:quote 2-3:quote 3-4:quote 4-5:quote");
          ( text "next=end",
            "0-1:def 1-2:def 2-3:def 3-4:def 4-5:_ 5-6:quote 6-7:quote \
             7-8:quote" );
        ];
      fork =
        [
          ( text " standalone",
            "0-2:quote 2-3:quote 3-4:quote 4-5:quote 5-6:quote 6-7:quote \
             7-8:quote 8-9:quote 9-10:quote 10-11:quote" );
          ( text "after=value",
            "0-1:def 1-2:def 2-3:def 3-4:def 4-5:def 5-6:_ 6-7:quote 7-8:quote \
             8-9:quote 9-10:quote 10-11:quote" );
        ];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "properties";
      prefix = [ (text "[x]", "0-3:header") ];
      main =
        [
          (text "  ;same after section", "0-21:comment");
          (text "k:v", "0-1:def 1-2:_ 2-3:quote");
        ];
      fork =
        [
          (text "   [a]#post", "0-6:header 6-11:comment");
          (text "[b]  y:z", "0-3:header 3-6:def 6-7:_ 7-8:quote");
          (text "  [c]  ", "0-5:header 5-7:def");
        ];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "properties";
      prefix =
        [ (text "k=v\\\\", "0-1:def 1-2:_ 2-3:quote 3-4:quote 4-5:quote") ];
      main =
        [
          (text "# comment interferes", "0-20:comment");
          (text "a", "0-1:def");
          (text "z=\\", "0-1:def 1-2:_ 2-3:quote");
        ];
      fork =
        [
          (text "\\", "0-1:quote");
          (text "\\", "0-1:quote");
          (text "v", "0-1:quote");
          (text "next", "0-1:def 1-2:def 2-3:def 3-4:def");
        ];
      line_comment = None;
      autocomplete = None;
    };
  ]

let protobuf_completion =
  Some
    [
      "package";
      "message";
      "import";
      "syntax";
      "required";
      "optional";
      "repeated";
      "reserved";
      "default";
      "extensions";
      "packed";
      "bool";
      "bytes";
      "double";
      "enum";
      "float";
      "string";
      "int32";
      "int64";
      "uint32";
      "uint64";
      "sint32";
      "sint64";
      "fixed32";
      "fixed64";
      "sfixed32";
      "sfixed64";
      "option";
      "service";
      "rpc";
      "returns";
    ]

let protobuf =
  [
    {
      name = "protobuf";
      prefix = [];
      main =
        [
          ( text "syntax = \"proto3\"; // comment",
            "0-6:keyword 6-7:_ 7-8:_ 8-9:_ 9-17:string 17-18:_ 18-19:_ \
             19-29:comment" );
          ( text "bool BOOL True optionality Package",
            "0-4:keyword 4-5:_ 5-9:keyword 9-10:_ 10-14:variable 14-15:_ \
             15-26:variable 26-27:_ 27-34:keyword" );
          ( text "int32é string_ string$ _c9   _",
            "0-5:keyword 5-6:variable 6-7:_ 7-14:variable 14-15:_ \
             15-21:keyword 21-22:_ 22-23:_ 23-26:variable 26-29:_ \
             29-30:variable" );
          ( units
              [|
                201;
                99;
                108;
                97;
                105;
                114;
                32;
                55358;
                56741;
                32;
                95;
                95;
                32;
                55296;
                56320;
                32;
                55296;
              |],
            "0-6:variable 6-7:_ 7-9:variable 9-10:_ 10-12:variable 12-13:_ \
             13-15:variable 15-16:_ 16-17:variable" );
          ( text "0xFACE -0xAf +0x9 0Xff .5 5. -12 +.7e-2 12D+3 -7e . - +",
            "0-6:number 6-7:_ 7-12:number 12-13:_ 13-17:number 17-18:_ \
             18-19:number 19-22:variable 22-23:_ 23-25:number 25-26:_ \
             26-27:number 27-28:_ 28-29:_ 29-32:number 32-33:_ 33-39:number \
             39-40:_ 40-45:number 45-46:_ 46-48:number 48-49:variable 49-50:_ \
             50-51:_ 51-52:_ 52-53:_ 53-54:_ 54-55:_" );
          ( text "\"\" \"a\"\"b\" 'a''b' \"escape\\\"x\"",
            "0-2:string 2-3:_ 3-9:string 9-10:_ 10-16:string 16-17:_ \
             17-26:string 26-27:variable 27-28:_" );
          (text "'x'' 'tail", "0-6:string 6-10:variable");
          (text "\"unterminated", "0-1:_ 1-13:variable");
          (text "\"a\"\"b\"\"", "0-6:string 6-7:_");
          (text "/ + //tail", "0-1:_ 1-2:_ 2-3:_ 3-4:_ 4-10:comment");
          (text "\t", "0-1:_");
          ( text "option message import reserved enum rpc returns",
            "0-6:keyword 6-7:_ 7-14:keyword 14-15:_ 15-21:keyword 21-22:_ \
             22-30:keyword 30-31:_ 31-35:keyword 35-36:_ 36-39:keyword 39-40:_ \
             40-47:keyword" );
        ];
      fork = [];
      line_comment = None;
      autocomplete = protobuf_completion;
    };
  ]
