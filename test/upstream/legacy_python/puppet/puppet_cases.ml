(* Token traces from legacy-modes 6.5.5 (cee55a6909d5497a48960d19ed7d53ce8e5d59a7)
   and the pinned streamparser 6.0.0 StringStream. Each entry is a UTF-16
   end offset, with an optional style. Consecutive lines share state. *)
module Mode = Codemirror_ml_legacy_modes.Mode
module Stream = Mode.Stream

let puppet = Codemirror_ml_legacy_modes.Puppet.puppet
let text = Mode.text

let code_units units =
  match Mode.Text.of_code_units units with
  | Ok text -> text
  | Error _ -> invalid_arg "Invalid UTF-16 fixture"

let check_line label state (line, expected) =
  let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
  let rec read tokens =
    if Stream.eol stream then String.concat " " (List.rev tokens)
    else
      let start = Stream.pos stream in
      Stream.set_start stream start;
      let style = puppet.token stream state in
      let stop = Stream.pos stream in
      if stop <= start then failwith (Printf.sprintf "%s: stalled at %d" label start);
      let token =
        match style with
        | None -> string_of_int stop
        | Some style -> Printf.sprintf "%d:%s" stop style
      in
      read (token :: tokens)
  in
  if Mode.Text.length line = 0 then puppet.blank_line state 2;
  let actual = read [] in
  if actual <> expected then
    failwith (Printf.sprintf "%s\nexpected %s\nreceived %s" label expected actual)

let trace label lines =
  let state = puppet.start_state 2 in
  List.iteri
    (fun i line -> check_line (Printf.sprintf "%s, line %d" label (i + 1)) state line)
    lines

let fork label before original copied =
  let state = puppet.start_state 2 in
  check_line label state before;
  let copy = puppet.copy_state state in
  check_line label state original;
  check_line label copy copied

let () =
  assert (puppet.name = "puppet");
  assert (puppet.merge_tokens && puppet.language_data = None);
  assert (puppet.indent (puppet.start_state 2) (text "}") ~unit_width:2 = None);
  trace "keywords, atoms and builtins" [
    (text "class define site node include foo, import inherits", "5:keyword 6 12:keyword 13 17:keyword 18 22:keyword 23 30:keyword 31 36:def 42:keyword 43 51:keyword");
    (text "case if else in and elsif default or false true running present absent file directory undef", "4:keyword 5 7:keyword 8 12:keyword 13 15:keyword 16 19:keyword 20 25:keyword 26 33:keyword 34 36:keyword 37 42:atom 43 47:atom 48 55:atom 56 63:atom 64 70:atom 71 75:builtin 76 85:atom 86 91:atom");
    (text "action augeas burst chain computer cron destination dport exec file filebucket group host icmp iniface interface jump k5login limit log_level log_prefix macauthorization", "6:builtin 7 13:builtin 14 19:builtin 20 25:builtin 26 34:builtin 35 39:builtin 40 51:builtin 52 57:builtin 58 62:builtin 63 67:builtin 68 78:builtin 79 84:builtin 85 89:builtin 90 94:builtin 95 102:builtin 103 112:builtin 113 117:builtin 118 125:builtin 126 131:builtin 132 141:builtin 142 152:builtin 153 169:builtin");
    (text "mailalias maillist mcx mount nagios_command nagios_contact nagios_contactgroup nagios_host nagios_hostdependency nagios_hostescalation nagios_hostextinfo nagios_hostgroup nagios_service", "9:builtin 10 18:builtin 19 22:builtin 23 28:builtin 29 43:builtin 44 58:builtin 59 78:builtin 79 90:builtin 91 112:builtin 113 134:builtin 135 153:builtin 154 170:builtin 171 185:builtin");
    (text "nagios_servicedependency nagios_serviceescalation nagios_serviceextinfo nagios_servicegroup nagios_timeperiod name notify outiface package proto reject resources router schedule scheduled_task", "24:builtin 25 49:builtin 50 71:builtin 72 91:builtin 92 109:builtin 110 114:builtin 115 121:builtin 122 130:builtin 131 138:builtin 139 144:builtin 145 151:builtin 152 161:builtin 162 168:builtin 169 177:builtin 178 192:builtin");
    (text "selboolean selmodule service source sport ssh_authorized_key sshkey stage state table tidy todest toports tosource user vlan yumrepo zfs zone zpool", "10:builtin 11 20:builtin 21 28:builtin 29 35:builtin 36 41:builtin 42 60:builtin 61 67:builtin 68 73:builtin 74 79:builtin 80 85:builtin 86 90:builtin 91 97:builtin 98 105:builtin 106 114:builtin 115 119:builtin 120 124:builtin 125 132:builtin 133 136:builtin 137 141:builtin 142 147:builtin");
    (text "constructor toString hasOwnProperty valueOf __proto__ CLASS Class A A::B AA::B", "11 12 20 21 35 36 43 44 53 54 59:def 60 65:def 66 67 68 69 70 72 73 78:def");
  ];
  trace "declarations and priority" [
    (text "class my::class {", "5:keyword 6 16:def 17:bracket");
    (text "  custom::type { \"name\":", "2 14:def 15 16:bracket 17 23:string 24");
    (text "    x => present, ensure  => true,", "4 5:tag 6 8:operator 9 16:atom 17 18 24:tag 26 28:operator 29 33:atom 34");
    (text "    @@user {, @external::type {, @@@foo {,", "4 6:atom 10:builtin 11 12:bracket 13 14 15:atom 29:def 30 31:bracket 32 33 34 36:atom 39:def 40 41:bracket 42");
    (text "    X{: A::B A1::B Camel::Case", "4 5:def 6:bracket 7 8 9 10 12 13 18:def 19 30:def");
    (text "    package { file { if abc {", "4 11:builtin 12 13:bracket 14 18:builtin 19 20:bracket 21 23:keyword 24 28:def 29:bracket");
    (text "    a( ab( #hidden( @ foo(", "4 5 9:def 10 11 18:def 19 20 25:def 26");
    (text "    if => true, => = }", "4 6:tag 7 9:operator 10 14:atom 15 16 18:operator 19 20:operator 21 22:bracket");
    (text "    # a comment with punctuation => $ignored", "4 44:comment");
    (text "  }", "2 3:bracket");
  ];
  trace "persistent definition and include" [
    (text "node example {", "4:keyword 5 13:def 14:bracket");
    (text "file original {", "4:builtin 5 14:def 15:bracket");
    (text "user $x {", "4:builtin 5 7:variable 8 9:bracket");
    (text "include", "7:keyword");
    (text "", "");
    (text "\t  ", "3");
    (text "$var imported::name, next", "4:variable 5 21:def 25");
    (text "include continued", "7:keyword 8 17:def");
    (text "include #not-a-comment", "7:keyword 8 22:def");
    (text "include x", "7:keyword 8 9:def");
    (text "include bundle {", "7:keyword 8 15:def 16:def");
    (text "if abc {", "2:keyword 3 7:def 8:bracket");
    (text "include next", "7:keyword 8 12:def");
  ];
  trace "variables and namespace backtracking" [
    (text "$var ${mod::name} $::top $mixedCase $lower::v9 $Foo::bar $fooBar::baz $::Foo::bar", "4:variable 5 17:variable 18 24:variable 25 35:variable 36 46:variable 47 51:variable 52 56 57 64:variable 65 69 70 76:variable 77 81");
    (text "$a::b::c} $a::b:: $a::::b $a:: $:::: $:: $9 $a_1 $name} ${x ${} $$", "9:variable 10 15:variable 16 17 18 20:variable 21 22 23 25 26 28:variable 29 30 31 32:error 33 34 35 36 37 38:error 39 40 41 43:variable 44 48:variable 49 55:variable 56 59:variable 60 61:error 62:bracket 63:bracket 64 65:error 66:error");
    (text "$😀 $é $_ $a-B $ ::some::word", "1:error 2 3 4 5:error 6 7 9:variable 10 12:variable 14 15 16:error 17 18 23 24 29");
  ];
  trace "strings and Unicode" [
    (text "\"head $var ${ns::key} $! \\$escaped \\\\$also_escaped end\"", "6:string 10:variableName.special 11 21:variableName.special 22 23:error 55:string");
    (text "'single $name' \"escaped quote\\\" rest", "14:string 15 31:string 32 36");
    (text "\"head", "5:string");
    (text "", "");
    (text "\t   ", "4");
    (text "\t 😀 $continued", "2 5:string 15:variableName.special");
    (text "  \\$skip ending\" tail", "2 16:string 17 21");
    (text "'unterminated", "13:string");
    (text "$direct", "7:variableName.special");
    (text "finished'", "9:string");
    (code_units [| 0x22; 0xd800; 0x24; 0x78; 0xdc00; 0x22; 0xd800; 0x41 |], "2:string 4:variableName.special 6:string 8");
    (code_units [| 0xe9; 0x20; 0xd83d; 0xde00; 0x20; 0x85; 0x180e; 0x200b; 0xfeff; 0x78; 0x2028; 0x7a |], "1 2 3 4 5 6 7 8 9 10 11 12");
  ];
  trace "operators, numbers and slash delimiters" [
    (text "123abc 0xFF 12.34 1_2 5-6 -9 9word =>= == = >", "3:number 6 7 8:number 11 12 14:number 17 18 19:number 21 22 23:number 25 26 28 29 34:tag 35 37:operator 38:operator 39 40:operator 41:operator 42 43:operator 44 45");
    (text "/foo/i /a\\/b/ / /missing", "5:string.special 6 7 11:string.special 12 15:string.special 16 17:string.special 24");
    (text "x-y a:b c::::d :: ::ending", "3 4 5 7 8 9 10 11 12 14 15 16 17 18 19 26");
    (text "/missing", "1:string.special 8");
  ];
  fork "double-quoted continuation" (text "\"open", "5:string")
    (text "closed\"", "7:string")
    (text "$value end\"", "6:variableName.special 7 11:string");
  fork "include continuation" (text "include", "7:keyword")
    (text "one", "3:def")
    (text "two", "3:def");
  fork "definition continuation" (text "class demo {tail", "5:keyword 6 11:def 16:def")
    (text "}", "1:bracket")
    (text " name { $x", "1 6:def 7:bracket 8 10:variable")
