(* Ported from CodeMirror Legacy Modes 6.5.5, mode/dockerfile.js,
   at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Simple_mode

type state = Simple_mode.state

let re ?flags source = regexp ?flags ~suffix_independent:true source
let shells = "run|cmd|entrypoint|shell"

let instructions =
  "(from|expose|" ^ shells
  ^ "|arg|from|maintainer|label|env|add|copy|volume|user|workdir|onbuild|stopsignal|healthcheck|shell)"

let start =
  [
    rule ~regexp:(re {|\s*#.*$|}) ~token:(Style "comment") ~sol:true ();
    rule
      ~regexp:(re ~flags:"i" {|(\s*)\b(from)\b|})
      ~token:(Captures [ None; Some "keyword" ])
      ~sol:true ~transition:(Next "from") ();
    rule
      ~regexp:(re ~flags:"i" ({|(\s*)|} ^ instructions ^ {|(\s*)(#.*)?$|}))
      ~token:(Captures [ None; Some "keyword"; None; Some "error" ])
      ~sol:true ();
    rule
      ~regexp:(re ~flags:"i" ({|(\s*)(|} ^ shells ^ {|)(\s+\[)|}))
      ~token:(Captures [ None; Some "keyword"; None ])
      ~sol:true ~transition:(Next "array") ();
    rule
      ~regexp:(re ~flags:"i" {|(\s*)(expose)(\s+)|})
      ~token:(Captures [ None; Some "keyword"; None ])
      ~sol:true ~transition:(Next "expose") ();
    rule
      ~regexp:(re ~flags:"i" ({|(\s*)|} ^ instructions ^ {|(\s+)|}))
      ~token:(Captures [ None; Some "keyword"; None ])
      ~sol:true ~transition:(Next "arguments") ();
    rule ~regexp:(re {|.|}) ();
  ]

let from =
  [
    rule ~regexp:(re {|\s*$|}) ~transition:(Next "start") ();
    rule ~regexp:(re {|(\s*)(#.*)$|})
      ~token:(Captures [ None; Some "error" ])
      ~transition:(Next "start") ();
    rule
      ~regexp:(re ~flags:"i" {|(\s*\S+\s+)(as)|})
      ~token:(Captures [ None; Some "keyword" ])
      ~transition:(Next "start") ();
    rule ~transition:(Next "start") ();
  ]

let single =
  [
    rule ~regexp:(re {|(?:[^\\']|\\.)|}) ~token:(Style "string") ();
    rule ~regexp:(re {|'|}) ~token:(Style "string") ~transition:Pop ();
  ]

let double =
  [
    rule ~regexp:(re {|(?:[^\\"]|\\.)|}) ~token:(Style "string") ();
    rule ~regexp:(re {|"|}) ~token:(Style "string") ~transition:Pop ();
  ]

let array =
  [
    rule ~regexp:(re {|\]|}) ~transition:(Next "start") ();
    rule ~regexp:(re {|"(?:[^\\"]|\\.)*"?|}) ~token:(Style "string") ();
  ]

let expose =
  [
    rule ~regexp:(re {|\d+$|}) ~token:(Style "number")
      ~transition:(Next "start") ();
    rule ~regexp:(re {|[^\d]+$|}) ~transition:(Next "start") ();
    rule ~regexp:(re {|\d+|}) ~token:(Style "number") ();
    rule ~regexp:(re {|[^\d]+|}) ();
    rule ~transition:(Next "start") ();
  ]

let arguments =
  [
    rule ~regexp:(re {|\s*#.*$|}) ~token:(Style "comment") ~sol:true ();
    rule
      ~regexp:(re {|"(?:[^\\"]|\\.)*"?$|})
      ~token:(Style "string") ~transition:(Next "start") ();
    rule ~regexp:(re {|"|}) ~token:(Style "string") ~transition:(Push "double")
      ();
    rule
      ~regexp:(re {|'(?:[^\\']|\\.)*'?$|})
      ~token:(Style "string") ~transition:(Next "start") ();
    rule ~regexp:(re {|'|}) ~token:(Style "string") ~transition:(Push "single")
      ();
    rule ~regexp:(re {|[^#"']+[\\`]$|}) ();
    rule ~regexp:(re {|[^#"']+$|}) ~transition:(Next "start") ();
    rule ~regexp:(re {|[^#"']+|}) ();
    rule ~transition:(Next "start") ();
  ]

let docker_file =
  simple_mode_exn ~language_data:(Mode.data ~line:"#" []) ~start
    [
      ("from", from);
      ("single", single);
      ("double", double);
      ("array", array);
      ("expose", expose);
      ("arguments", arguments);
    ]
