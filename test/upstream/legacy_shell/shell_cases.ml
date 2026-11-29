(* Token and indentation snapshots from @codemirror/legacy-modes 6.5.5
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7). *)
open Oracle_cases

let run () =
  check_mode "shell" Codemirror_ml_legacy_modes.Shell.shell ~line:"#"
    ~brackets:[ "("; "["; "{"; "'"; "\""; "`" ]
    ~autocomplete:
      [
        "true";
        "false";
        "if";
        "then";
        "do";
        "else";
        "elif";
        "while";
        "until";
        "for";
        "in";
        "esac";
        "fi";
        "fin";
        "fil";
        "done";
        "exit";
        "set";
        "unset";
        "export";
        "function";
        "ab";
        "awk";
        "bash";
        "beep";
        "cat";
        "cc";
        "cd";
        "chown";
        "chmod";
        "chroot";
        "clear";
        "cp";
        "curl";
        "cut";
        "diff";
        "echo";
        "find";
        "gawk";
        "gcc";
        "get";
        "git";
        "grep";
        "hg";
        "kill";
        "killall";
        "ln";
        "ls";
        "make";
        "mkdir";
        "openssl";
        "mv";
        "nc";
        "nl";
        "node";
        "npm";
        "ping";
        "ps";
        "restart";
        "rm";
        "rmdir";
        "sed";
        "service";
        "sh";
        "shopt";
        "shred";
        "source";
        "sort";
        "sleep";
        "ssh";
        "start";
        "stop";
        "su";
        "sudo";
        "svn";
        "tee";
        "telnet";
        "top";
        "touch";
        "vi";
        "vim";
        "wall";
        "wc";
        "wget";
        "who";
        "write";
        "yes";
        "zsh";
      ]
    [
      [
        (text "#!/bin/sh", "9:meta", [ None ]);
        (text "  #! indented", "2:- 13:comment", [ None ]);
        ( text "if true; then echo \"hi\"; else false; fi",
          "2:keyword 3:- 7:atom 8:- 9:- 13:keyword 14:- 18:builtin 19:- \
           23:string 24:- 25:- 29:keyword 30:- 35:atom 36:- 37:- 39:keyword",
          [ None ] );
        ( text "A=123 123abc 12-7 -x --long + = x-y",
          "1:def 2:operator 5:number 6:- 12:- 13:- 15:number 17:attribute 18:- \
           20:attribute 21:- 27:attribute 28:- 29:operator 30:- 31:operator \
           32:- 35:-",
          [ None ] );
        ( text "echo \\# '$x' \"hi $name ${user} bye\"",
          "4:builtin 5:- 7:- 8:- 12:string 13:- 17:string 22:def 23:string \
           30:def 35:string",
          [ None ] );
      ];
      [
        ( text "echo $(a (b) 'c' \"$x\" `d`) $9 $name $",
          "4:builtin 5:- 12:quote 13:quote 16:string 17:quote 18:string 20:def \
           21:string 26:quote 27:- 29:def 30:- 35:def 36:- 37:def",
          [ None ] );
        ( text "echo `x ${a} y` `unterminated",
          "4:builtin 5:- 8:quote 12:def 15:quote 16:- 29:quote",
          [ None ] );
        (text "end`", "4:quote", [ None ]);
      ];
      [
        (text "cat <<-  'EOF'", "3:builtin 4:- 14:string.special", [ None ]);
        (text "  EOF", "5:string.special", [ None ]);
        (text "hello", "5:string.special", [ None ]);
        (text "", "", [ None ]);
        (text "EOF", "3:string.special", [ None ]);
        ( text "test <<<word <<MARK tail",
          "4:- 5:- 8:operator 12:- 13:- 19:string.special 24:string.special",
          [ None ] );
        (text "MARK", "4:string.special", [ None ]);
        (text "echo end", "4:builtin 5:- 8:-", [ None ]);
      ];
      [
        (text "<<'end\"", "7:string.special", [ None ]);
        (text "end", "3:string.special", [ None ]);
        (text "<<  R", "5:string.special", [ None ]);
        (text "R", "1:string.special", [ None ]);
        ( text "< <<'unclosed",
          "1:- 2:- 4:string.special 13:string.special",
          [ None ] );
        (text "line", "4:string.special", [ None ]);
        ( units [| 0xd800; 0x20; 0xd83d; 0xde00; 0x20; 0x6e; 0x3d; 0x31 |],
          "8:string.special",
          [ None ] );
      ];
      [
        (text "<<''", "4:string.special", [ None ]);
        (text "whatever", "8:string.special", [ None ]);
        (text "'''", "3:string.special", [ None ]);
        (text "true", "4:string.special", [ None ]);
      ];
      [
        ( text "echo \"close$\" `d \\` tail` \"escaped\\\" x\"",
          "4:builtin 5:- 13:string 14:- 25:quote 26:- 39:string",
          [ None ] );
        ( text "0x10 .7 -3 stdout true false node hasOwnProperty __proto__",
          "4:- 5:- 7:- 8:- 10:attribute 11:- 17:- 18:- 22:atom 23:- 28:atom \
           29:- 33:builtin 34:- 48:- 49:- 58:-",
          [ None ] );
      ];
    ]
