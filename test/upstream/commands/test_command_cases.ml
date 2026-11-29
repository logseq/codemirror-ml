(* Direct fixtures from CodeMirror @codemirror/commands 6.11.2,
   2d2511920a7201ba65e3a9d86e5bd941aef8dc25, test/test-commands.ts
   (MIT, see LICENSE). The numeric fixture ID is the upstream source line. *)

open Codemirror_ml_commands.Command_descriptor

let direct_cases =
  [
    (20, IndentMore, false, "adds indentation",
     "one\ntwo|\nthree", "one\n  two|\nthree");
    (23, IndentMore, false, "indents all lines in a range",
     "one\n<two\nthree>", "one\n  <two\n  three>");
    (26, IndentMore, false, "doesn't double-indent a given line",
     "on|e|\n<two\nth><ree\nfour>", "  on|e|\n  <two\n  th><ree\n  four>");
    (29, IndentMore, false, "ignores lines if a range selection ends directly at their start",
     "on<e\ntwo\n>three", "  on<e\n  two\n>three");
    (36, IndentLess, false, "removes indentation",
     "one\n  two|\nthree", "one\ntwo|\nthree");
    (39, IndentLess, false, "removes one unit of indentation",
     "one\n    two|\n     three|", "one\n  two|\n   three|");
    (42, IndentLess, false, "dedents all lines in a range",
     "one\n  <two\n  three>", "one\n<two\nthree>");
    (45, IndentLess, false, "takes tabs into account",
     "   \tone|\n  \ttwo|", "  one|\n  two|");
    (48, IndentLess, false, "can split tabs",
     "\tone|", "  one|");
    (75, InsertNewlineKeepIndent, false, "keeps indentation",
     "  one|", "  one\n  |");
    (78, InsertNewlineKeepIndent, false, "keeps zero indentation",
     "one|two", "one\n|two");
    (81, InsertNewlineKeepIndent, false, "deletes the selection",
     "if x:\n  one<two\n  three>four", "if x:\n  one\n  |four");
    (121, InsertNewlineAndIndent, false, "doesn't indent when previous line lacks indentation",
     "foo|", "foo\n|");
    (124, InsertNewlineAndIndent, false, "indents when previous line uses two space indentation",
     "  foo|", "  foo\n  |");
    (127, InsertNewlineAndIndent, false, "indents when previous line uses four space indentation",
     "    foo|", "    foo\n    |");
    (130, InsertNewlineAndIndent, true, "indents when previous line uses tab indentation",
     "\tfoo|", "\tfoo\n\t|");
    (133, InsertNewlineAndIndent, true, "indents when previous line uses tab indentation and short alignment",
     "\t  foo|", "\t  foo\n\t  |");
    (142, DeleteTrailingWhitespace, false, "deletes trailing whitespace",
     "foo   ", "foo");
    (145, DeleteTrailingWhitespace, false, "checks multiple lines",
     "one\ntwo \nthree   \n   ", "one\ntwo\nthree\n");
    (148, DeleteTrailingWhitespace, false, "can handle empty lines",
     "one  \n\ntwo ", "one\n\ntwo");
    (157, DeleteGroupForward, false, "deletes a word",
     "one |two three", "one | three");
    (160, DeleteGroupForward, false, "deletes a word with leading space",
     "one| two three", "one| three");
    (163, DeleteGroupForward, false, "deletes a group of punctuation",
     "one|...two", "one|two");
    (166, DeleteGroupForward, false, "deletes a group of space",
     "one|  \ttwo", "one|two");
    (169, DeleteGroupForward, false, "deletes a newline",
     "one|\ntwo", "one|two");
    (172, DeleteGroupForward, false, "stops deleting at a newline",
     "one| \n two", "one|\n two");
    (175, DeleteGroupForward, false, "stops deleting after a newline",
     "one|\n two", "one| two");
    (178, DeleteGroupForward, false, "deletes up to the end of the doc",
     "one|two", "one|");
    (181, DeleteGroupForward, false, "does nothing at the end of the doc",
     "one|", "one|");
    (190, DeleteGroupBackward, false, "deletes a word",
     "one two| three", "one | three");
    (193, DeleteGroupBackward, false, "deletes a word with trailing space",
     "one two |three", "one |three");
    (196, DeleteGroupBackward, false, "deletes a group of punctuation",
     "one...|two", "one|two");
    (199, DeleteGroupBackward, false, "deletes a group of space",
     "one \t |two", "one|two");
    (202, DeleteGroupBackward, false, "deletes a newline",
     "one\n|two", "one|two");
    (205, DeleteGroupBackward, false, "stops deleting at a newline",
     "one \n |two", "one \n|two");
    (208, DeleteGroupBackward, false, "stops deleting after a newline",
     "one \n|two", "one |two");
    (211, DeleteGroupBackward, false, "deletes up to the start of the doc",
     "one|two", "|two");
    (220, MoveLineUp, false, "can move a line up",
     "one\ntwo|\nthree", "two|\none\nthree");
    (223, MoveLineUp, false, "preserves multiple cursors on a single line",
     "one\nt|w|o|\n", "t|w|o|\none\n");
    (226, MoveLineUp, false, "moves selected blocks as one",
     "one\ntwo\nthr<ee\nfour\nfive>\n", "one\nthr<ee\nfour\nfive>\ntwo\n");
    (229, MoveLineUp, false, "moves blocks made of multiple ranges as one",
     "one\n<two\nth>ree\nfo|u<r\nfive>\n", "<two\nth>ree\nfo|u<r\nfive>\none\n");
    (232, MoveLineUp, false, "does not include a trailing line after a range",
     "one\n<two\nthree\n>four", "<two\nthree\n>one\nfour");
    (241, MoveLineDown, false, "can move a line own",
     "one\ntwo|\nthree", "one\nthree\ntwo|");
    (244, MoveLineDown, false, "preserves multiple cursors on a single line",
     "one\nt|w|o|\nthree", "one\nthree\nt|w|o|");
    (247, MoveLineDown, false, "moves selected blocks as one",
     "one\ntwo\nthr<ee\nfour\nfive>\nsix", "one\ntwo\nsix\nthr<ee\nfour\nfive>");
    (250, MoveLineDown, false, "moves blocks made of multiple ranges as one",
     "one\n<two\nth>ree\nfo|u<r\nfive>\nsix\n", "one\nsix\n<two\nth>ree\nfo|u<r\nfive>\n");
    (253, MoveLineDown, false, "does not include a trailing line after a range",
     "one\n<two\nthree\n>four\n", "one\nfour\n<two\nthree\n>");
    (256, MoveLineDown, false, "clips the selection when moving to the end of the doc",
     "one\n<two\nthree\n>four", "one\nfour\n<two\nthree>");
  ]
