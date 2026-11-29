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

let http =
  [
    {
      name = "http";
      prefix = [];
      main =
        [
          ( text "GET /path?x=🦥 HTTP/1.1",
            "0-3:keyword 3-4:_ 4-14:string.special 14-15:_ 15-23:keyword" );
          (text "Host: example.org", "0-5:atom 5-17:string");
          (text "X-Empty:", "0-8:atom");
          (text "invalid", "0-7:error");
          (text "\t  folded", "0-9:string");
          (text " folded2: x", "0-11:string");
          (text ": bare", "0-1:atom 1-6:string");
          (text "", "");
          (text "Content-Type: body", "0-18:_");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [];
      main =
        [
          ( text "HTTP/2.0 399 Success",
            "0-8:keyword 8-9:_ 9-12:atom 12-13:_ 13-20:_" );
          (text "Content-Type: text/plain", "0-13:atom 13-24:string");
          (text "", "");
          (text "body", "0-4:_");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [];
      main =
        [
          ( text "HTTP/1.1 400 Error",
            "0-8:keyword 8-9:_ 9-12:error 12-13:_ 13-18:_" );
          (text "X: y", "0-2:atom 2-4:string");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [];
      main =
        [
          ( text " HTTP/1.0 099 not good",
            "0-1:_ 1-9:keyword 9-10:_ 10-13:error 13-14:_ 14-22:_" );
          (text "No colon", "0-8:error");
          (text "", "");
          (text "GET / HTTP/1.1", "0-14:_");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [];
      main =
        [
          (text "GET / HTTP/1.1", "0-14:error");
          (text "Anchor: good", "0-7:atom 7-12:string");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [];
      main =
        [
          ( text "GET /path HTTP/1.1 ",
            "0-3:keyword 3-4:_ 4-9:string.special 9-10:_ 10-19:error" );
          (text "Fold: x", "0-5:atom 5-7:string");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [];
      main =
        [
          (text "GET nope", "0-3:keyword 3-4:_ 4-8:string.special");
          (text "HTTP/1.1", "0-8:keyword");
          (text "X: y", "0-2:atom 2-4:string");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [];
      main =
        [
          (text "HTTP/1.1 XXX", "0-8:keyword 8-9:_ 9-12:error");
          (text "valid: x", "0-6:atom 6-8:string");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [];
      main =
        [
          (text "HTTP/1.1 100", "0-8:keyword 8-9:_ 9-12:atom");
          (text "Header: x", "0-9:_");
          (text "Other: y", "0-6:atom 6-8:string");
        ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [ (text "POST ", "0-4:keyword 4-5:_") ];
      main =
        [
          (text "/other HTTP/1.1", "0-6:string.special 6-7:_ 7-15:keyword");
          (text "X: a", "0-2:atom 2-4:string");
          (text "", "");
          (text "X: b", "0-4:_");
        ];
      fork =
        [
          (text "their-path", "0-10:string.special");
          (text "HTTP/2.0", "0-8:keyword");
          (text "X: b", "0-2:atom 2-4:string");
        ];
      line_comment = None;
      autocomplete = None;
    };
    {
      name = "http";
      prefix = [];
      main = [ (text "", ""); (text "HTTP/1.0 195 ok", "0-15:_") ];
      fork = [];
      line_comment = None;
      autocomplete = None;
    };
  ]

let mbox_completion =
  Some
    [
      "From";
      "Sender";
      "Reply-To";
      "To";
      "Cc";
      "Bcc";
      "Message-ID";
      "In-Reply-To";
      "References";
      "Resent-From";
      "Resent-Sender";
      "Resent-To";
      "Resent-Cc";
      "Resent-Bcc";
      "Resent-Message-ID";
      "Return-Path";
      "Received";
      "Date";
      "Subject";
      "Comments";
      "Keywords";
      "Resent-Date";
    ]

let mbox =
  [
    {
      name = "mbox";
      prefix = [];
      main =
        [
          (text "X-Unrecognized: unknown", "0-23:_");
          ( text "From who@example.org Mon Jan 1 2026",
            "0-5:atom 5-20:link 20-35:atom" );
          (text "Subject: mail <name@example.org>", "0-9:atom 9-32:header");
          ( text "To: Name <friend@example.org>, <other@example.net>",
            "0-4:atom 4-9:string 9-29:string link 29-31:string 31-50:string \
             link" );
          (text "Message-ID: <id@example.com>", "0-12:atom 12-28:string link");
          (text "Date: today <ignored>", "0-6:atom 6-21:string");
          (text "X-Custom: <odd>", "0-9:atom 9-10:string 10-15:string link");
          (text "\t folded <two>", "0-1:_ 1-9:string 9-14:string link");
          (text "subject: lowercase", "0-8:atom 8-18:string");
          (text "From:without-required-space", "0-5:atom 5-27:string");
          (text "", "");
          (text "X-Falls-Outside: tail", "0-21:_");
          (text "Subject: Reopens", "0-9:atom 9-16:header");
          (text "  fold line", "0-1:_ 1-11:header");
          (text "From nobody", "0-5:atom 5-11:atom");
          (text "From a b@c date", "0-5:atom 5-7:atom 7-10:link 10-15:atom");
          (text "raw body", "0-8:_");
          (text "X-Ignored: foo", "0-14:_");
        ];
      fork = [];
      line_comment = None;
      autocomplete = mbox_completion;
    };
    {
      name = "mbox";
      prefix =
        [
          (text "From sender@x Sat", "0-5:atom 5-13:link 13-17:atom");
          (text "Subject: hello", "0-9:atom 9-14:header");
        ];
      main =
        [
          (text "\tmore", "0-1:_ 1-5:header");
          (text "", "");
          (text "X-custom: <lost>", "0-16:_");
        ];
      fork =
        [
          (text " one <topic>", "0-1:_ 1-12:header");
          ( text "X-custom: brack<eted> lo",
            "0-9:atom 9-15:string 15-21:string link 21-24:string" );
          (text "\t<fold>", "0-1:_ 1-7:string link");
          (text "From: <origin>", "0-6:atom 6-14:string link");
        ];
      line_comment = None;
      autocomplete = mbox_completion;
    };
    {
      name = "mbox";
      prefix = [];
      main =
        [
          (text "To:\tmissing", "0-11:_");
          (text "To: good", "0-4:atom 4-8:string");
          ( text "X: <> bodies",
            "0-2:atom 2-3:string 3-5:string link 5-12:string" );
          (text "References:", "0-11:atom");
          (text "From text\ta@b time", "0-5:atom 5-13:link 13-18:atom");
          (text "From  \t @a", "0-5:atom 5-10:atom");
          (text "From a@b@c @no a@ z", "0-5:atom 5-10:link 10-19:atom");
        ];
      fork = [];
      line_comment = None;
      autocomplete = mbox_completion;
    };
  ]

let toml =
  [
    {
      name = "toml";
      prefix = [];
      main =
        [
          (text "# comment", "0-9:comment");
          (text "  [section]", "0-2:_ 2-11:atom");
          (text "[[array]] trailing", "0-9:atom 9-10:_ 10-18:property");
          (text "[bad", "0-4:property");
          ( text "a.b = truefalse",
            "0-3:property 3-4:_ 4-5:_ 5-6:_ 6-10:atom 10-15:atom" );
          ( text "ke\ty = -10.5e2 # comment",
            "0-4:property 4-5:_ 5-6:_ 6-7:_ 7-12:number 12-13:_ 13-14:number \
             14-15:_ 15-24:comment" );
          ( text "actual = 2026-11-29T12:00:00.1Z",
            "0-6:property 6-7:_ 7-8:_ 8-9:_ 9-31:atom" );
          ( text "negative = +1 -.5 2. 0x120",
            "0-8:property 8-9:_ 9-10:_ 10-11:_ 11-12:_ 12-13:number 13-14:_ \
             14-15:_ 15-16:_ 16-17:number 17-18:_ 18-19:number 19-20:_ 20-21:_ \
             21-22:number 22-23:_ 23-26:number" );
          ( text "nums = [1, [-2], false, ]",
            "0-4:property 4-5:_ 5-6:_ 6-7:_ 7-8:bracket 8-9:number 9-10:_ \
             10-11:_ 11-12:bracket 12-14:number 14-15:bracket 15-16:_ 16-17:_ \
             17-22:atom 22-23:_ 23-24:_ 24-25:bracket" );
          ( text "\"key\" = \"str\\\"ing\"",
            "0-5:string 5-6:_ 6-7:_ 7-8:_ 8-18:string" );
          ( text "'key' = 'literal\\'x'",
            "0-5:string 5-6:_ 6-7:_ 7-8:_ 8-20:string" );
          ( units [| 34; 55357; 56510; 34; 32; 61; 32; 34; 55296; 34 |],
            "0-4:string 4-5:_ 5-6:_ 6-7:_ 7-10:string" );
          (text "  \t", "0-3:_");
          (text "array=[true", "0-5:property 5-6:_ 6-7:bracket 7-11:atom");
          (text "false]", "0-5:atom 5-6:bracket");
          (text "good=1", "0-4:property 4-5:_ 5-6:number");
        ];
      fork = [];
      line_comment = Some "#";
      autocomplete = None;
    };
    {
      name = "toml";
      prefix =
        [
          ( text "arr = [[1,",
            "0-3:property 3-4:_ 4-5:_ 5-6:_ 6-7:bracket 7-8:bracket 8-9:number \
             9-10:_" );
          ( text "2], \"\"\"first",
            "0-1:number 1-2:bracket 2-3:_ 3-4:_ 4-12:string" );
        ];
      main =
        [
          (text "", "");
          (text "still in string", "0-15:string");
          (text "escaped \\\"\"\"", "0-12:string");
          ( text "\"\"\", false]",
            "0-3:string 3-4:_ 4-5:_ 5-10:atom 10-11:bracket" );
          (text "\"fresh\"=1", "0-7:string 7-8:_ 8-9:number");
        ];
      fork =
        [
          (text "done\"\"\"]", "0-7:string 7-8:bracket");
          (text "next = 7", "0-4:property 4-5:_ 5-6:_ 6-7:_ 7-8:number");
        ];
      line_comment = Some "#";
      autocomplete = None;
    };
    {
      name = "toml";
      prefix = [ (text "k='''one", "0-1:property 1-2:_ 2-8:string") ];
      main =
        [
          (text "two''x", "0-6:string");
          (text "three''' ## comment", "0-8:string 8-9:_ 9-19:comment");
          (text "a = ''''''", "0-1:property 1-2:_ 2-3:_ 3-4:_ 4-10:string");
        ];
      fork =
        [
          (text "''' next", "0-3:string 3-4:_ 4-5:_ 5-6:_ 6-7:_ 7-8:_");
          (text "a = \"\"\"\"\"\"", "0-1:property 1-2:_ 2-3:_ 3-4:_ 4-10:string");
        ];
      line_comment = Some "#";
      autocomplete = None;
    };
    {
      name = "toml";
      prefix = [ (text "v = 1", "0-1:property 1-2:_ 2-3:_ 3-4:_ 4-5:number") ];
      main =
        [
          (text "\"a\"=2", "0-3:string 3-4:_ 4-5:number");
          (text "\t\"b\"=3", "0-1:_ 1-4:property 4-5:_ 5-6:number");
          (text "x=[1", "0-1:property 1-2:_ 2-3:bracket 3-4:number");
          (text "  # comment", "0-2:_ 2-11:comment");
          (text "  3]", "0-2:_ 2-3:number 3-4:bracket");
          (text "after = 1", "0-5:property 5-6:_ 6-7:_ 7-8:_ 8-9:number");
        ];
      fork = [];
      line_comment = Some "#";
      autocomplete = None;
    };
  ]

let yaml =
  [
    {
      name = "yaml";
      prefix = [];
      main =
        [
          (text "---", "0-3:def");
          (text "...next", "0-3:def 3-4:_ 4-5:_ 5-6:_ 6-7:_");
          (text " - item", "0-3:meta 3-4:_ 4-5:_ 5-6:_ 6-7:_");
          (text " \t- list", "0-4:meta 4-5:_ 5-6:_ 6-7:_ 7-8:_");
          (text "# x", "0-3:comment");
          (text "x#n # comment", "0-1:_ 1-2:_ 2-3:_ 3-4:_ 4-13:comment");
          ( text "simple   : value",
            "0-6:atom 6-7:_ 7-8:_ 8-9:_ 9-11:meta 11-12:_ 12-13:_ 13-14:_ \
             14-15:_ 15-16:_" );
          (text "white :   true", "0-5:atom 5-6:_ 6-10:meta 10-14:keyword");
          ( text "truth: true ",
            "0-5:atom 5-7:meta 7-8:_ 8-9:_ 9-10:_ 10-11:_ 11-12:_" );
          (text "odd: FALSE", "0-3:atom 3-5:meta 5-10:keyword");
          ( text "literal: true#no",
            "0-7:atom 7-9:meta 9-10:_ 10-11:_ 11-12:_ 12-13:_ 13-14:_ 14-15:_ \
             15-16:_" );
          (text " num: -1.,2", "0-4:atom 4-6:meta 6-11:number");
          (text "bad: 1  ", "0-3:atom 3-5:meta 5-6:_ 6-7:_ 7-8:_");
          ( text "quoted: 'a\\'b' \"hi\\\"x\"",
            "0-6:atom 6-8:meta 8-12:string 12-13:_ 13-22:string" );
          (text "unclosed: 'test", "0-8:atom 8-10:meta 10-15:string");
          ( units [| 97; 58; 160; 233; 55357; 56510; 55296 |],
            "0-1:atom 1-3:meta 3-4:_ 4-5:_ 5-6:_ 6-7:_" );
          (text "no:space", "0-1:_ 1-2:_ 2-3:_ 3-4:_ 4-5:_ 5-6:_ 6-7:_ 7-8:_");
          (text "  !tag : yes", "0-6:atom 6-7:_ 7-9:meta 9-12:keyword");
          (text "'quoted': yes", "0-8:string 8-10:meta 10-13:keyword");
          (text "@: no", "0-1:_ 1-2:_ 2-3:_ 3-4:_ 4-5:_");
          (text ": yes", "0-1:_ 1-2:_ 2-3:_ 3-4:_ 4-5:_");
          (text "a # bad: key", "0-1:_ 1-2:_ 2-12:comment");
          (text "a: yes", "0-1:atom 1-3:meta 3-6:keyword");
        ];
      fork = [];
      line_comment = Some "#";
      autocomplete = None;
    };
    {
      name = "yaml";
      prefix = [ (text "foo: |", "0-3:atom 3-5:meta 5-6:meta") ];
      main =
        [
          (text "  literal💾", "0-11:string");
          (text "\t  indented", "0-11:string");
          (text "  # whole-line comment", "0-22:string");
          (text "  'quotes at new line", "0-21:string");
          (text "", "");
          (text "less: > ", "0-4:atom 4-6:meta 6-8:meta");
          (text " next line", "0-10:string");
          (text "x: no", "0-1:atom 1-3:meta 3-5:keyword");
        ];
      fork =
        [
          (text "x: no", "0-1:atom 1-3:meta 3-5:keyword");
          (text "  deeper: &anchor_5.x-y", "0-8:atom 8-10:meta 10-23:variable");
          (text "at: *a-", "0-2:atom 2-4:meta 4-6:variable 6-7:_");
          (text "dash: --", "0-4:atom 4-6:meta 6-7:_ 7-8:_");
        ];
      line_comment = Some "#";
      autocomplete = None;
    };
    {
      name = "yaml";
      prefix = [];
      main =
        [
          ( text "a: {b: 1, c: 2 , d: no}",
            "0-1:atom 1-3:meta 3-4:meta 4-5:_ 5-7:meta 7-8:number 8-9:meta \
             9-11:atom 11-13:meta 13-15:number 15-16:meta 16-18:atom \
             18-20:meta 20-21:_ 21-22:_ 22-23:meta" );
          (text " a: 5", "0-2:atom 2-4:meta 4-5:number");
          ( text "list: [yes, no, {foo: -12,bar: 34}, 9]",
            "0-4:atom 4-6:meta 6-7:meta 7-8:_ 8-9:_ 9-10:_ 10-11:meta 11-12:_ \
             12-13:_ 13-14:_ 14-15:meta 15-16:_ 16-17:meta 17-18:_ 18-19:_ \
             19-20:_ 20-22:meta 22-25:number 25-26:meta 26-27:_ 27-28:_ \
             28-29:_ 29-31:meta 31-33:number 33-34:meta 34-35:meta 35-36:_ \
             36-37:_ 37-38:meta" );
          ( text "aa: {a: 1,2, b: 5}",
            "0-2:atom 2-4:meta 4-5:meta 5-6:_ 6-8:meta 8-11:number 11-12:meta \
             12-14:atom 14-16:meta 16-17:number 17-18:meta" );
          ( text "flow: [ a\\,b, c]",
            "0-4:atom 4-6:meta 6-7:meta 7-8:_ 8-9:_ 9-10:_ 10-11:_ 11-12:_ \
             12-13:meta 13-14:_ 14-15:_ 15-16:meta" );
          ( text "flow: { a: a\\,b, c: x }",
            "0-4:atom 4-6:meta 6-7:meta 7-8:_ 8-9:_ 9-11:meta 11-12:_ 12-13:_ \
             13-14:_ 14-15:_ 15-16:meta 16-18:atom 18-20:meta 20-21:_ 21-22:_ \
             22-23:meta" );
          (text "} ] ,", "0-1:meta 1-2:_ 2-3:meta 3-4:_ 4-5:_");
          (text "d: &valid", "0-1:atom 1-3:meta 3-9:variable");
          ( text "e: *a- # comment",
            "0-1:atom 1-3:meta 3-5:variable 5-6:_ 6-7:_ 7-16:comment" );
        ];
      fork = [];
      line_comment = Some "#";
      autocomplete = None;
    };
    {
      name = "yaml";
      prefix =
        [
          ( text "state: {x: 1,",
            "0-5:atom 5-7:meta 7-8:meta 8-9:_ 9-11:meta 11-12:number 12-13:meta"
          );
        ];
      main =
        [
          (text "b: no}", "0-1:atom 1-3:meta 3-4:_ 4-5:_ 5-6:meta");
          (text "}", "0-1:meta");
          (text "a: 5", "0-1:atom 1-3:meta 3-4:_");
        ];
      fork =
        [
          (text "two: 2}", "0-3:atom 3-5:meta 5-6:number 6-7:meta");
          (text "again: yes", "0-5:atom 5-7:meta 7-10:keyword");
        ];
      line_comment = Some "#";
      autocomplete = None;
    };
    {
      name = "yaml";
      prefix = [];
      main =
        [
          (text "alpha\t :\t1", "0-5:atom 5-6:_ 6-7:_ 7-9:meta 9-10:number");
          (text "a:  \t", "0-1:atom 1-5:meta");
          (text "???: 3", "0-3:atom 3-5:meta 5-6:number");
          ( text "a  :# nope",
            "0-1:_ 1-2:_ 2-3:_ 3-4:_ 4-5:_ 5-6:_ 6-7:_ 7-8:_ 8-9:_ 9-10:_" );
          (text "x : : yes", "0-1:atom 1-2:_ 2-4:meta 4-6:meta 6-9:keyword");
          (text " [, : yes", "0-3:atom 3-4:_ 4-6:meta 6-9:keyword");
          ( text "  key   # barrier : v",
            "0-1:_ 1-2:_ 2-3:_ 3-4:_ 4-5:_ 5-6:_ 6-7:_ 7-8:_ 8-21:comment" );
          (text "a : \"", "0-1:atom 1-2:_ 2-4:meta 4-5:string");
          ( text "a: |   more",
            "0-1:atom 1-3:meta 3-7:meta 7-8:_ 8-9:_ 9-10:_ 10-11:_" );
          (text "  x", "0-1:_ 1-2:_ 2-3:_");
        ];
      fork = [];
      line_comment = Some "#";
      autocomplete = None;
    };
  ]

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
