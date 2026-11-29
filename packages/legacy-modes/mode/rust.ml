(* Ported from CodeMirror Legacy Modes 6.5.5, mode/rust.js,
   at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Simple_mode

type state = Simple_mode.state

(* A leading word boundary is redundant on these suffix matches when the
   pattern must consume an ASCII word character first. *)
let re source = regexp ~suffix_independent:true source

let start =
  [
    rule ~regexp:(re {|b?"|}) ~token:(Style "string")
      ~transition:(Next "string") ();
    rule ~regexp:(re {|b?r"|}) ~token:(Style "string")
      ~transition:(Next "string_raw") ();
    rule ~regexp:(re {|b?r#+"|}) ~token:(Style "string")
      ~transition:(Next "string_raw_hash") ();
    rule
      ~regexp:
        (re {|'(?:[^'\\]|\\(?:[nrt0'"]|x[\da-fA-F]{2}|u\{[\da-fA-F]{6}\}))'|})
      ~token:(Style "string.special") ();
    rule
      ~regexp:(re {|b'(?:[^']|\\(?:['\\nrt0]|x[\da-fA-F]{2}))'|})
      ~token:(Style "string.special") ();
    rule
      ~regexp:
        (re
           (String.concat ""
              [
                {|(?:(?:[0-9][0-9_]*)(?:(?:[Ee][+-]?[0-9_]+)|\.[0-9_]+(?:[Ee][+-]?[0-9_]+)?)(?:f32|f64)?)|(?:0(?:b[01_]+|(?:o[0-7_]+)||};
                {|(?:x[0-9a-fA-F_]+))|(?:[0-9][0-9_]*))(?:u8|u16|u32|u64|i8|i16|i32|i64|isize|usize)?|};
              ]))
      ~token:(Style "number") ();
    rule
      ~regexp:
        (re
           {|(let(?:\s+mut)?|fn|enum|mod|struct|type|union)(\s+)([a-zA-Z_][a-zA-Z0-9_]*)|})
      ~token:(Captures [ Some "keyword"; None; Some "def" ])
      ();
    rule
      ~regexp:
        (re
           (String.concat ""
              [
                {|(?:abstract|alignof|as|async|await|box|break|continue|const|crate|do|dyn|else|enum|extern|fn|for|final|if|impl|in|loop||};
                {|macro|match|mod|move|offsetof|override|priv|proc|pub|pure|ref|return|self|sizeof|static|struct|super|trait|type|typeof||};
                {|union|unsafe|unsized|use|virtual|where|while|yield)\b|};
              ]))
      ~token:(Style "keyword") ();
    rule
      ~regexp:
        (re
           {|(?:Self|isize|usize|char|bool|u8|u16|u32|u64|f16|f32|f64|i8|i16|i32|i64|str|Option)\b|})
      ~token:(Style "atom") ();
    rule
      ~regexp:(re {|(?:true|false|Some|None|Ok|Err)\b|})
      ~token:(Style "builtin") ();
    rule
      ~regexp:(re {|(fn)(\s+)([a-zA-Z_][a-zA-Z0-9_]*)|})
      ~token:(Captures [ Some "keyword"; None; Some "def" ])
      ();
    rule ~regexp:(re {|#!?\[.*\]|}) ~token:(Style "meta") ();
    rule ~regexp:(re {|\/\/.*|}) ~token:(Style "comment") ();
    rule ~regexp:(re {|\/\*|}) ~token:(Style "comment")
      ~transition:(Next "comment") ();
    rule ~regexp:(re {|[-+\/*=<>!]+|}) ~token:(Style "operator") ();
    rule ~regexp:(re {|[a-zA-Z_]\w*!|}) ~token:(Style "macroName") ();
    rule ~regexp:(re {|[a-zA-Z_]\w*|}) ~token:(Style "variable") ();
    rule ~regexp:(re {|[\{\[\(]|}) ~indent:true ();
    rule ~regexp:(re {|[\}\]\)]|}) ~dedent:true ();
  ]

let string =
  [
    rule ~regexp:(re {|"|}) ~token:(Style "string") ~transition:(Next "start")
      ();
    rule ~regexp:(re {|(?:[^\\"]|\\(?:.|$))*|}) ~token:(Style "string") ();
  ]

let string_raw =
  [
    rule ~regexp:(re {|"|}) ~token:(Style "string") ~transition:(Next "start")
      ();
    rule ~regexp:(re {|[^"]*|}) ~token:(Style "string") ();
  ]

let string_raw_hash =
  [
    rule ~regexp:(re {|"#+|}) ~token:(Style "string") ~transition:(Next "start")
      ();
    rule ~regexp:(re {|(?:[^"]|"(?!#))*|}) ~token:(Style "string") ();
  ]

let comment =
  [
    rule ~regexp:(re {|.*?\*\/|}) ~token:(Style "comment")
      ~transition:(Next "start") ();
    rule ~regexp:(re {|.*|}) ~token:(Style "comment") ();
  ]

let rust =
  simple_mode_exn ~name:"rust" ~dont_indent_states:[ "comment" ]
    ~language_data:
      (Mode.data ~line:"//" ~block:("/*", "*/")
         ~indent_on_input:(Mode.test (Mode.regexp {|^\s*\}$|}))
         [])
    ~start
    [
      ("string", string);
      ("string_raw", string_raw);
      ("string_raw_hash", string_raw_hash);
      ("comment", comment);
    ]
