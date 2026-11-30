(* Ported from CodeMirror Legacy Modes 6.5.5, mode/factor.js,
   at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Simple_mode

type state = Simple_mode.state

let re source = regexp ~suffix_independent:true source

let start =
  [
    rule ~regexp:(re {|#?!.*|}) ~token:(Style "comment") ();
    rule ~regexp:(re {|"""|}) ~token:(Style "string")
      ~transition:(Next "string3") ();
    rule ~regexp:(re {|(STRING:)(\s)|})
      ~token:(Captures [ Some "keyword"; None ])
      ~transition:(Next "string2") ();
    rule ~regexp:(re {|\S*?"|}) ~token:(Style "string")
      ~transition:(Next "string") ();
    rule
      ~regexp:
        (re {|(?:0x[\d,a-f]+)|(?:0o[0-7]+)|(?:0b[0,1]+)|(?:\-?\d+.?\d*)(?=\s)|})
      ~token:(Style "number") ();
    rule
      ~regexp:(re {|((?:GENERIC)|\:?\:)(\s+)(\S+)(\s+)(\()|})
      ~token:
        (Captures [ Some "keyword"; None; Some "def"; None; Some "bracket" ])
      ~transition:(Next "stack") ();
    rule
      ~regexp:(re {|(M\:)(\s+)(\S+)(\s+)(\S+)|})
      ~token:(Captures [ Some "keyword"; None; Some "def"; None; Some "tag" ])
      ();
    rule ~regexp:(re {|USING\:|}) ~token:(Style "keyword")
      ~transition:(Next "vocabulary") ();
    rule
      ~regexp:(re {|(USE\:|IN\:)(\s+)(\S+)(?=\s|$)|})
      ~token:(Captures [ Some "keyword"; None; Some "tag" ])
      ();
    rule
      ~regexp:(re {|(\S+\:)(\s+)(\S+)(?=\s|$)|})
      ~token:(Captures [ Some "keyword"; None; Some "def" ])
      ();
    rule
      ~regexp:
        (re
           {|(?:;|\\|t|f|if|loop|while|until|do|PRIVATE>|<PRIVATE|\.|\S*\[|\]|\S*\{|\})(?=\s|$)|})
      ~token:(Style "keyword") ();
    rule ~regexp:(re {|\S+[\)>\.\*\?]+(?=\s|$)|}) ~token:(Style "builtin") ();
    rule ~regexp:(re {|[\)><]+\S+(?=\s|$)|}) ~token:(Style "builtin") ();
    rule ~regexp:(re {|(?:[\+\-\=\/\*<>])(?=\s|$)|}) ~token:(Style "keyword") ();
    rule ~regexp:(re {|\S+|}) ~token:(Style "variable") ();
    rule ~regexp:(re {|\s+|.|}) ();
  ]

let vocabulary =
  [
    rule ~regexp:(re {|;|}) ~token:(Style "keyword") ~transition:(Next "start")
      ();
    rule ~regexp:(re {|\S+|}) ~token:(Style "tag") ();
    rule ~regexp:(re {|\s+|.|}) ();
  ]

let string =
  [
    rule ~regexp:(re {|(?:[^\\]|\\.)*?"|}) ~token:(Style "string")
      ~transition:(Next "start") ();
    rule ~regexp:(re {|.*|}) ~token:(Style "string") ();
  ]

let string2 =
  [
    (* The upstream caret is relative to the remaining stream. *)
    rule ~regexp:(re {|;|}) ~token:(Style "keyword") ~transition:(Next "start")
      ();
    rule ~regexp:(re {|.*|}) ~token:(Style "string") ();
  ]

let string3 =
  [
    rule
      ~regexp:(re {|(?:[^\\]|\\.)*?"""|})
      ~token:(Style "string") ~transition:(Next "start") ();
    rule ~regexp:(re {|.*|}) ~token:(Style "string") ();
  ]

let stack =
  [
    rule ~regexp:(re {|\)|}) ~token:(Style "bracket") ~transition:(Next "start")
      ();
    rule ~regexp:(re {|--|}) ~token:(Style "bracket") ();
    rule ~regexp:(re {|\S+|}) ~token:(Style "meta") ();
    rule ~regexp:(re {|\s+|.|}) ();
  ]

let factor =
  simple_mode_exn ~name:"factor"
    ~dont_indent_states:[ "start"; "vocabulary"; "string"; "string3"; "stack" ]
    ~language_data:(Mode.data ~line:"!" []) ~start
    [
      ("vocabulary", vocabulary);
      ("string", string);
      ("string2", string2);
      ("string3", string3);
      ("stack", stack);
    ]
