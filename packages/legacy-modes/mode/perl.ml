(* Ported from @codemirror/legacy-modes mode/perl.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

let unit_at line index =
  if index < 0 || index >= Text.length line then -1 else Text.get line index

let ascii_at line index =
  let code = unit_at line index in
  if code >= 0 && code < 128 then Char.chr code else '\255'

let digit = function '0' .. '9' -> true | _ -> false
let upper = function 'A' .. 'Z' -> true | _ -> false
let lower = function 'a' .. 'z' -> true | _ -> false
let letter ch = upper ch || lower ch || ch = '_'
let word ch = letter ch || digit ch
let variable_name ch = word ch || ch = '$'
let digit_or_separator ch = digit ch || ch = '_'

let hex_digit = function
  | 'a' .. 'f' | 'A' .. 'F' -> true
  | ch -> digit_or_separator ch

let binary_digit = function '0' | '1' | '_' -> true | _ -> false

let rec scan line predicate index =
  if predicate (ascii_at line index) then scan line predicate (index + 1)
  else index

let look stream offset =
  ascii_at (Stream.string stream) (Stream.pos stream + offset)

let eat stream predicate =
  let from = Stream.pos stream in
  let stop = scan (Stream.string stream) predicate from in
  Stream.set_pos stream stop;
  stop > from

let eat_one stream predicate =
  if predicate (look stream 0) then (
    Stream.set_pos stream (Stream.pos stream + 1);
    true)
  else false

let eat_char stream ch = eat_one stream (Char.equal ch)

let matches line from literal =
  let length = String.length literal in
  let rec equal index =
    index = length
    || String.get literal index = ascii_at line (from + index)
       && equal (index + 1)
  in
  equal 0

type word_style = Keyword | Definition | Operator | Builtin

let vocabulary =
  [|
    ("%", Operator);
    ("&", Operator);
    ("*", Operator);
    ("+", Operator);
    (",", Operator);
    ("-", Operator);
    (".", Operator);
    ("/", Operator);
    (":", Operator);
    ("<", Operator);
    ("=", Operator);
    (">", Operator);
    ("?", Operator);
    ("^", Operator);
    ("x", Operator);
    ("|", Operator);
    ("!=", Operator);
    ("!~", Operator);
    ("$!", Builtin);
    ("$\"", Builtin);
    ("$#", Builtin);
    ("$$", Builtin);
    ("$%", Builtin);
    ("$&", Builtin);
    ("$'", Builtin);
    ("$(", Builtin);
    ("$)", Builtin);
    ("$*", Builtin);
    ("$+", Builtin);
    ("$,", Builtin);
    ("$-", Builtin);
    ("$.", Builtin);
    ("$/", Builtin);
    ("$0", Builtin);
    ("$1", Builtin);
    ("$:", Builtin);
    ("$;", Builtin);
    ("$<", Builtin);
    ("$=", Builtin);
    ("$>", Builtin);
    ("$?", Builtin);
    ("$@", Builtin);
    ("$[", Builtin);
    ("$\\", Builtin);
    ("$]", Builtin);
    ("$^", Builtin);
    ("$_", Builtin);
    ("$`", Builtin);
    ("$a", Builtin);
    ("$b", Builtin);
    ("$|", Builtin);
    ("$~", Builtin);
    ("%!", Builtin);
    ("%+", Builtin);
    ("%-", Builtin);
    ("&&", Operator);
    ("**", Operator);
    ("*=", Operator);
    ("++", Operator);
    ("+=", Operator);
    ("--", Operator);
    ("-=", Operator);
    ("->", Operator);
    ("..", Operator);
    ("//", Operator);
    ("::", Operator);
    ("<<", Operator);
    ("<=", Operator);
    ("==", Operator);
    ("=>", Operator);
    ("=~", Operator);
    (">=", Operator);
    (">>", Operator);
    ("@+", Builtin);
    ("@-", Builtin);
    ("@F", Builtin);
    ("@_", Builtin);
    ("do", Keyword);
    ("eq", Operator);
    ("ge", Operator);
    ("gt", Operator);
    ("if", Keyword);
    ("lc", Keyword);
    ("le", Operator);
    ("lt", Operator);
    ("my", Definition);
    ("ne", Operator);
    ("no", Keyword);
    ("or", Operator);
    ("uc", Keyword);
    ("||", Operator);
    ("~~", Operator);
    ("$NR", Builtin);
    ("$RS", Builtin);
    ("$^A", Builtin);
    ("$^C", Builtin);
    ("$^D", Builtin);
    ("$^E", Builtin);
    ("$^F", Builtin);
    ("$^H", Builtin);
    ("$^I", Builtin);
    ("$^L", Builtin);
    ("$^M", Builtin);
    ("$^N", Builtin);
    ("$^O", Builtin);
    ("$^P", Builtin);
    ("$^R", Builtin);
    ("$^S", Builtin);
    ("$^T", Builtin);
    ("$^V", Builtin);
    ("$^W", Builtin);
    ("$^X", Builtin);
    ("%^H", Builtin);
    ("...", Operator);
    ("<=>", Operator);
    ("END", Builtin);
    ("TIE", Builtin);
    ("abs", Keyword);
    ("and", Operator);
    ("chr", Keyword);
    ("cmp", Operator);
    ("cos", Keyword);
    ("die", Keyword);
    ("eof", Keyword);
    ("exp", Keyword);
    ("for", Keyword);
    ("hex", Keyword);
    ("int", Keyword);
    ("log", Keyword);
    ("map", Keyword);
    ("new", Keyword);
    ("not", Operator);
    ("oct", Keyword);
    ("ord", Keyword);
    ("our", Definition);
    ("pop", Keyword);
    ("pos", Keyword);
    ("ref", Keyword);
    ("say", Keyword);
    ("sin", Keyword);
    ("sub", Keyword);
    ("tie", Keyword);
    ("use", Keyword);
    ("vec", Keyword);
    ("xor", Operator);
    ("$ARG", Builtin);
    ("$ENV", Builtin);
    ("$GID", Builtin);
    ("$OFS", Builtin);
    ("$ORS", Builtin);
    ("$PID", Builtin);
    ("$SIG", Builtin);
    ("$UID", Builtin);
    ("%ENV", Builtin);
    ("%INC", Builtin);
    ("%SIG", Builtin);
    ("@ARG", Builtin);
    ("@INC", Builtin);
    ("ARGV", Builtin);
    ("GETC", Builtin);
    ("READ", Builtin);
    ("bind", Keyword);
    ("chop", Keyword);
    ("dump", Keyword);
    ("each", Keyword);
    ("else", Keyword);
    ("eval", Keyword);
    ("exec", Keyword);
    ("exit", Keyword);
    ("fork", Keyword);
    ("getc", Keyword);
    ("glob", Keyword);
    ("goto", Keyword);
    ("grep", Keyword);
    ("join", Keyword);
    ("keys", Keyword);
    ("kill", Keyword);
    ("last", Keyword);
    ("link", Keyword);
    ("lock", Keyword);
    ("next", Keyword);
    ("open", Keyword);
    ("pack", Keyword);
    ("pipe", Keyword);
    ("push", Keyword);
    ("rand", Keyword);
    ("read", Keyword);
    ("recv", Keyword);
    ("redo", Keyword);
    ("seek", Keyword);
    ("send", Keyword);
    ("sort", Keyword);
    ("sqrt", Keyword);
    ("stat", Keyword);
    ("tell", Keyword);
    ("tied", Keyword);
    ("time", Keyword);
    ("wait", Keyword);
    ("warn", Keyword);
    ("when", Keyword);
    ("$ARGV", Builtin);
    ("$EGID", Builtin);
    ("$EUID", Builtin);
    ("$OFMT", Builtin);
    ("@ARGV", Builtin);
    ("BEGIN", Builtin);
    ("PRINT", Builtin);
    ("STDIN", Builtin);
    ("UNTIE", Builtin);
    ("alarm", Keyword);
    ("atan2", Keyword);
    ("bless", Keyword);
    ("break", Keyword);
    ("chdir", Keyword);
    ("chmod", Keyword);
    ("chomp", Keyword);
    ("chown", Keyword);
    ("close", Keyword);
    ("crypt", Keyword);
    ("elsif", Keyword);
    ("fcntl", Keyword);
    ("flock", Keyword);
    ("given", Keyword);
    ("index", Keyword);
    ("ioctl", Keyword);
    ("local", Definition);
    ("lstat", Keyword);
    ("mkdir", Keyword);
    ("print", Keyword);
    ("reset", Keyword);
    ("rmdir", Keyword);
    ("semop", Keyword);
    ("shift", Keyword);
    ("sleep", Keyword);
    ("split", Keyword);
    ("srand", Keyword);
    ("state", Keyword);
    ("study", Keyword);
    ("times", Keyword);
    ("umask", Keyword);
    ("undef", Keyword);
    ("untie", Keyword);
    ("utime", Keyword);
    ("while", Keyword);
    ("write", Keyword);
    ("$ERRNO", Builtin);
    ("$MATCH", Builtin);
    ("%ERRNO", Builtin);
    ("PRINTF", Builtin);
    ("STDERR", Builtin);
    ("STDOUT", Builtin);
    ("accept", Keyword);
    ("caller", Keyword);
    ("chroot", Keyword);
    ("delete", Keyword);
    ("exists", Keyword);
    ("fileno", Keyword);
    ("format", Keyword);
    ("gmtime", Keyword);
    ("import", Keyword);
    ("length", Keyword);
    ("listen", Keyword);
    ("msgctl", Keyword);
    ("msgget", Keyword);
    ("msgrcv", Keyword);
    ("msgsnd", Keyword);
    ("printf", Keyword);
    ("rename", Keyword);
    ("return", Keyword);
    ("rindex", Keyword);
    ("scalar", Keyword);
    ("select", Keyword);
    ("semctl", Keyword);
    ("semget", Keyword);
    ("shmctl", Keyword);
    ("shmget", Keyword);
    ("socket", Keyword);
    ("splice", Keyword);
    ("substr", Keyword);
    ("system", Keyword);
    ("unless", Keyword);
    ("unlink", Keyword);
    ("unpack", Keyword);
    ("values", Keyword);
    ("$OSNAME", Builtin);
    ("$PERLDB", Builtin);
    ("$SUBSEP", Builtin);
    ("ARGVOUT", Builtin);
    ("DESTROY", Builtin);
    ("binmode", Keyword);
    ("connect", Keyword);
    ("dbmopen", Keyword);
    ("default", Keyword);
    ("defined", Keyword);
    ("foreach", Keyword);
    ("getpgrp", Keyword);
    ("getppid", Keyword);
    ("lcfirst", Keyword);
    ("opendir", Keyword);
    ("package", Keyword);
    ("readdir", Keyword);
    ("require", Keyword);
    ("reverse", Keyword);
    ("seekdir", Keyword);
    ("setpgrp", Keyword);
    ("shmread", Keyword);
    ("sprintf", Keyword);
    ("symlink", Keyword);
    ("syscall", Keyword);
    ("sysopen", Keyword);
    ("sysread", Keyword);
    ("sysseek", Keyword);
    ("telldir", Keyword);
    ("ucfirst", Keyword);
    ("unshift", Keyword);
    ("waitpid", Keyword);
    ("$WARNING", Builtin);
    ("${^OPEN}", Builtin);
    ("READLINE", Builtin);
    ("closedir", Keyword);
    ("continue", Keyword);
    ("dbmclose", Keyword);
    ("endgrent", Keyword);
    ("endpwent", Keyword);
    ("formline", Keyword);
    ("getgrent", Keyword);
    ("getgrgid", Keyword);
    ("getgrnam", Keyword);
    ("getlogin", Keyword);
    ("getpwent", Keyword);
    ("getpwnam", Keyword);
    ("getpwuid", Keyword);
    ("readline", Keyword);
    ("readlink", Keyword);
    ("readpipe", Keyword);
    ("setgrent", Keyword);
    ("setpwent", Keyword);
    ("shmwrite", Keyword);
    ("shutdown", Keyword);
    ("syswrite", Keyword);
    ("truncate", Keyword);
    ("$BASETIME", Builtin);
    ("$OS_ERROR", Builtin);
    ("$PREMATCH", Builtin);
    ("${^MATCH}", Builtin);
    ("${^TAINT}", Builtin);
    ("%OS_ERROR", Builtin);
    ("STDIN_TOP", Builtin);
    ("TIEHANDLE", Builtin);
    ("bootstrap", Keyword);
    ("endnetent", Keyword);
    ("getnetent", Keyword);
    ("localtime", Keyword);
    ("prototype", Keyword);
    ("rewinddir", Keyword);
    ("setnetent", Keyword);
    ("wantarray", Keyword);
    ("$COMPILING", Builtin);
    ("$DEBUGGING", Builtin);
    ("$POSTMATCH", Builtin);
    ("STDERR_TOP", Builtin);
    ("STDOUT_TOP", Builtin);
    ("endhostent", Keyword);
    ("endservent", Keyword);
    ("gethostent", Keyword);
    ("getservent", Keyword);
    ("getsockopt", Keyword);
    ("sethostent", Keyword);
    ("setservent", Keyword);
    ("setsockopt", Keyword);
    ("socketpair", Keyword);
    ("$ARRAY_BASE", Builtin);
    ("$EVAL_ERROR", Builtin);
    ("$PROCESS_ID", Builtin);
    ("${^UNICODE}", Builtin);
    ("endprotoent", Keyword);
    ("getpeername", Keyword);
    ("getpriority", Keyword);
    ("getprotoent", Keyword);
    ("getsockname", Keyword);
    ("setpriority", Keyword);
    ("setprotoent", Keyword);
    ("$ACCUMULATOR", Builtin);
    ("$CHILD_ERROR", Builtin);
    ("$FORMAT_NAME", Builtin);
    ("${^ENCODING}", Builtin);
    ("${^PREMATCH}", Builtin);
    ("getnetbyaddr", Keyword);
    ("getnetbyname", Keyword);
    ("$INPLACE_EDIT", Builtin);
    ("$PERL_VERSION", Builtin);
    ("$PROGRAM_NAME", Builtin);
    ("$REAL_USER_ID", Builtin);
    ("${^POSTMATCH}", Builtin);
    ("${^UTF8CACHE}", Builtin);
    ("gethostbyaddr", Keyword);
    ("gethostbyname", Keyword);
    ("getservbyname", Keyword);
    ("getservbyport", Keyword);
    ("$REAL_GROUP_ID", Builtin);
    ("$SYSTEM_FD_MAX", Builtin);
    ("${^UTF8LOCALE}", Builtin);
    ("getprotobyname", Keyword);
    ("$LIST_SEPARATOR", Builtin);
    ("@LAST_MATCH_END", Builtin);
    ("$EXECUTABLE_NAME", Builtin);
    ("$FORMAT_FORMFEED", Builtin);
    ("$FORMAT_TOP_NAME", Builtin);
    ("${^GLOBAL_PHASE}", Builtin);
    ("${^WARNING_BITS}", Builtin);
    ("getprotobynumber", Keyword);
    ("$LAST_PAREN_MATCH", Builtin);
    ("$OLD_PERL_VERSION", Builtin);
    ("$OUTPUT_AUTOFLUSH", Builtin);
    ("%LAST_MATCH_START", Builtin);
    ("%LAST_PAREN_MATCH", Builtin);
    ("@LAST_MATCH_START", Builtin);
    ("$EFFECTIVE_USER_ID", Builtin);
    ("$EXTENDED_OS_ERROR", Builtin);
    ("$FORMAT_LINES_LEFT", Builtin);
    ("$INPUT_LINE_NUMBER", Builtin);
    ("${^RE_DEBUG_FLAGS}", Builtin);
    ("${^RE_TRIE_MAXBUF}", Builtin);
    ("$EFFECTIVE_GROUP_ID", Builtin);
    ("$FORMAT_PAGE_NUMBER", Builtin);
    ("$SUBSCRIPT_SEPARATOR", Builtin);
    ("$LAST_SUBMATCH_RESULT", Builtin);
    ("${^WIN32_SLOPPY_STAT}", Builtin);
    ("$FORMAT_LINES_PER_PAGE", Builtin);
    ("${^CHILD_ERROR_NATIVE}", Builtin);
    ("$INPUT_RECORD_SEPARATOR", Builtin);
    ("$OUTPUT_FIELD_SEPARATOR", Builtin);
    ("$EXCEPTIONS_BEING_CAUGHT", Builtin);
    ("$LAST_REGEXP_CODE_RESULT", Builtin);
    ("$OUTPUT_RECORD_SEPARATOR", Builtin);
    ("$FORMAT_LINE_BREAK_CHARACTERS", Builtin);
  |]

(* Most names are absent. Compare directly against the small, immutable Perl
   vocabulary by length and then by code unit. No token substring is built. *)
let longest_entry = String.length (fst vocabulary.(Array.length vocabulary - 1))

let classify stream =
  let line = Stream.string stream in
  let first = Stream.start stream in
  let length = Stream.pos stream - first in
  let rec compare_units spelling index =
    if index = length then 0
    else
      let order =
        Char.compare (ascii_at line (first + index)) (String.get spelling index)
      in
      if order = 0 then compare_units spelling (index + 1) else order
  in
  let rec search low high =
    if low >= high then None
    else
      let mid = low + ((high - low) / 2) in
      let spelling, style = vocabulary.(mid) in
      let order = Int.compare length (String.length spelling) in
      let order = if order = 0 then compare_units spelling 0 else order in
      if order = 0 then Some style
      else if order < 0 then search low mid
      else search (mid + 1) high
  in
  search 0 (Array.length vocabulary)

let keyword_style = Some "keyword"
let definition_style = Some "def"
let operator_style = Some "operator"
let builtin_style = Some "builtin"
let string_style = Some "string"
let meta_style = Some "meta"
let variable_style = Some "variable"
let comment_style = Some "comment"
let number_style = Some "number"

let identifier_style stream previous =
  if previous = ':' then meta_style
  else
    match classify stream with
    | Some Keyword -> keyword_style
    | Some Definition -> definition_style
    | Some Operator -> operator_style
    | Some Builtin -> builtin_style
    | None -> meta_style

let exponent line index =
  if ascii_at line index <> 'e' then index
  else
    let first = index + 1 in
    let first =
      match ascii_at line first with '+' | '-' -> first + 1 | _ -> first
    in
    let stop = scan line digit first in
    if stop = first then index else stop

let number_end line start first =
  (* Follow the priority of the two decimal branches. An underscore is allowed
     before a dot only when digits also follow the dot. Only those two branches
     accept a leading minus. *)
  let unsigned = if first = '-' then start + 1 else start in
  let initial = ascii_at line unsigned in
  if not (digit initial || initial = '.') then start
  else
    let base_digit =
      if first <> '0' then None
      else
        match ascii_at line (start + 1) with
        | 'x' when hex_digit (ascii_at line (start + 2)) -> Some hex_digit
        | 'b' when binary_digit (ascii_at line (start + 2)) -> Some binary_digit
        | _ -> None
    in
    match base_digit with
    | Some predicate -> scan line predicate (start + 3)
    | None ->
        let digits = scan line digit unsigned in
        let separated =
          if digits = unsigned then digits
          else scan line digit_or_separator digits
        in
        if
          ascii_at line separated = '.' && digit (ascii_at line (separated + 1))
        then exponent line (scan line digit (separated + 2))
        else if digits > unsigned && ascii_at line digits = '.' then digits + 1
        else if first <> '-' && digits > unsigned then exponent line separated
        else start

type chain_style = Quoted | Command | Words | Regexp | End | Data
type delimiter = { closer : char; style : chain_style }

type continuation =
  | Code
  | Scan_chain of delimiter * bool
  | Wait_for_replacement of delimiter
  | Until_line of Text.t

type state = { mutable continuation : continuation }

let chain_style = function
  | Quoted -> string_style
  | Command | Data -> builtin_style
  | Words -> Some "bracket"
  | Regexp -> Some "string.special"
  | End -> comment_style

let regexp_modifier = function
  | 'g' | 'o' | 's' | 'e' | 'x' | 'i' | 'm' | 'a' | 'c' | 'p' | 'l' | 'u' | 'd'
    ->
      true
  | _ -> false

let scan_chain stream state delimiter replacement =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec find index escaped =
    if index = length then (
      Stream.set_pos stream length;
      state.continuation <- Scan_chain (delimiter, replacement))
    else
      let ch = ascii_at line index in
      if (not escaped) && ch = delimiter.closer then (
        Stream.set_pos stream (index + 1);
        if replacement then state.continuation <- Wait_for_replacement delimiter
        else (
          state.continuation <- Code;
          if delimiter.style = Regexp then ignore (eat stream regexp_modifier)))
      else find (index + 1) ((not escaped) && ch = '\\')
  in
  find (Stream.pos stream) false;
  chain_style delimiter.style

let until_line stream state marker =
  if Text.equal (Stream.string stream) marker then state.continuation <- Code;
  Stream.skip_to_end stream;
  string_style

let start_until_line stream state marker =
  state.continuation <- Until_line marker;
  until_line stream state marker

let item_end = Mode.text "=cut"

let heredoc stream state start =
  let length = Stream.pos stream - start in
  let marker = Text.compact (Text.sub (Stream.string stream) start length) in
  start_until_line stream state marker

let quote stream state ch =
  if look stream (-3) = '<' && look stream (-2) = '<' then (
    let start = Stream.pos stream in
    ignore (eat stream word);
    let marker_start = Stream.start stream + 1 in
    if Stream.pos stream > marker_start && look stream 0 = ch then
      heredoc stream state marker_start
    else (
      Stream.set_pos stream start;
      scan_chain stream state { closer = ch; style = Quoted } false))
  else scan_chain stream state { closer = ch; style = Quoted } false

let closing_delimiter = function
  | '(' -> Some ')'
  | '[' -> Some ']'
  | '{' -> Some '}'
  | '<' -> Some '>'
  | ('^' | '\'' | '"' | '!' | '~' | '/') as ch -> Some ch
  | _ -> None

let quote_like stream state =
  let prefix, style =
    match look stream 0 with
    | 'x' | 'r' -> (1, Regexp)
    | 'q' -> (1, Quoted)
    | 'w' -> (1, Words)
    | _ -> (0, Quoted)
  in
  let opener = look stream prefix in
  match closing_delimiter opener with
  | None -> None
  | Some closer ->
      (* Upstream's eatSuffix stops at the last code unit. A paired opener
         at end of line is scanned again as part of the body. *)
      let delimiter_pos = Stream.pos stream + prefix in
      let length = Text.length (Stream.string stream) in
      Stream.set_pos stream
        (if opener = closer then delimiter_pos + 1
         else min (length - 1) (delimiter_pos + 1));
      scan_chain stream state { closer; style } false

let regexp_like stream state ~replacement =
  match closing_delimiter (look stream 0) with
  | None -> None
  | Some closer ->
      Stream.set_pos stream (Stream.pos stream + 1);
      scan_chain stream state { closer; style = Regexp } replacement

let may_replace = function
  | '/' | '>' | ']' | '}' | ')' -> false
  | ch -> not (word ch)

let follows_match_operator line index =
  (* Only the whitespace run directly before a slash can belong to the
     upstream prefix match. Different slashes cannot rescan that run. *)
  let rec previous index =
    let code = unit_at line index in
    if Stream.is_whitespace_code_unit code then previous (index - 1)
    else code = Char.code '~'
  in
  previous (index - 1)

let operator_char = function
  | ':' | '+' | '-' | '^' | '*' | '$' | '&' | '%' | '@' | '=' | '<' | '>' | '!'
  | '?' | '|' | '/' | '~' | '.' ->
      true
  | _ -> false

let sigil = function '$' | '@' | '%' | '&' -> true | _ -> false

let special_variable = function
  | '=' | '|' | '\\' | '-' | '#' | '?' | '@' | ';' | ':' | '&' | '`' | '~' | '^'
  | '!' | '[' | ']' | '*' | '\'' | '"' | '$' | '+' | '.' | ',' | '/' | '<' | '>'
  | '(' | ')' ->
      true
  | _ -> false

let eat_name stream predicate =
  eat stream predicate
  || (eat_char stream '{' && eat stream predicate && eat_char stream '}')

let variable stream ch =
  let start = Stream.pos stream in
  if ch = '$' && eat_name stream digit then builtin_style
  else (
    Stream.set_pos stream start;
    let special =
      ch <> '&'
      && ((eat_char stream '^' && eat_one stream upper)
         || ((not (sigil (look stream (-2)))) && eat_one stream special_variable)
         )
    in
    if special && Option.is_some (classify stream) then builtin_style
    else (
      Stream.set_pos stream start;
      if eat_name stream variable_name then
        if Option.is_some (classify stream) then builtin_style
        else variable_style
      else None))

let punctuation stream ch previous =
  if ch = '#' && previous <> '$' then (
    Stream.skip_to_end stream;
    comment_style)
  else if operator_char ch then (
    let start = Stream.pos stream in
    let line = Stream.string stream in
    let bound = Stream.start stream + longest_entry in
    (* The full operator run must be a vocabulary entry. Once it exceeds the
       longest entry, further scanning cannot change the result. *)
    let rec find_end index =
      if index <= bound && operator_char (ascii_at line index) then
        find_end (index + 1)
      else index
    in
    let stop = find_end start in
    if stop <= bound then Stream.set_pos stream stop;
    if stop <= bound && Option.is_some (classify stream) then operator_style
    else (
      Stream.set_pos stream start;
      None))
  else None

let sentinel stream state =
  let line = Stream.string stream in
  if matches line 1 "_END__" then
    scan_chain stream state { closer = '\000'; style = End } false
  else if matches line 1 "_DATA__" then
    scan_chain stream state { closer = '\000'; style = Data } false
  else if Text.length line = 5 && matches line 1 "_C__" then
    scan_chain stream state { closer = '\000'; style = Quoted } false
  else None

let identifier stream ch previous =
  let from = Stream.pos stream in
  let is_bare_key =
    word ch && previous = '{'
    && (look stream 0 = '}' || (eat stream word && look stream 0 = '}'))
  in
  if is_bare_key then string_style
  else (
    Stream.set_pos stream from;
    if upper ch then ignore (eat stream (fun ch -> upper ch || ch = '_'));
    let after_uppercase = look stream 0 in
    if upper ch && not (digit after_uppercase || lower after_uppercase) then
      identifier_style stream previous
    else if letter ch then (
      Stream.set_pos stream from;
      ignore (eat stream word);
      identifier_style stream previous)
    else None)

let code_token stream state =
  let line = Stream.string stream in
  let start = Stream.pos stream in
  let ch = ascii_at line start in
  let stop = number_end line start ch in
  if stop <> start then (
    Stream.set_pos stream stop;
    number_style)
  else if
    ch = '<'
    && ascii_at line (start + 1) = '<'
    && letter (ascii_at line (start + 2))
  then (
    let marker_start = Stream.start stream + 2 in
    Stream.set_pos stream (scan line word (start + 3));
    heredoc stream state marker_start)
  else if
    start = 0 && ch = '=' && matches line 0 "=item"
    && not (word (ascii_at line 5))
  then start_until_line stream state item_end
  else
    let previous = ascii_at line (start - 1) in
    Stream.set_pos stream (start + 1);
    let special =
      match ch with
      | '\'' | '"' -> quote stream state ch
      | 'q' when not (word previous) -> quote_like stream state
      | 'm' when not (word previous) ->
          regexp_like stream state ~replacement:false
      | ('s' | 'y') when may_replace previous ->
          regexp_like stream state ~replacement:true
      | 't' when may_replace previous && eat_char stream 'r' ->
          regexp_like stream state ~replacement:true
      | '`' -> scan_chain stream state { closer = ch; style = Command } false
      | '/' ->
          if follows_match_operator line start then
            scan_chain stream state { closer = ch; style = Regexp } false
          else operator_style
      | _ when sigil ch -> variable stream ch
      | _ -> None
    in
    match special with
    | Some _ -> special
    | None -> (
        match punctuation stream ch (look stream (-2)) with
        | Some _ as styled -> styled
        | None -> (
            let sentinel_style =
              if ch = '_' && Stream.pos stream = 1 then sentinel stream state
              else None
            in
            match sentinel_style with
            | Some _ -> sentinel_style
            | None -> identifier stream ch (look stream (-2))))

let token stream state =
  match state.continuation with
  | Scan_chain (delimiter, replacement) ->
      scan_chain stream state delimiter replacement
  | Until_line marker -> until_line stream state marker
  | Wait_for_replacement delimiter ->
      if Stream.eat_space stream then None
      else scan_chain stream state delimiter false
  | Code -> if Stream.eat_space stream then None else code_token stream state

let perl =
  Mode.Parser.create ~name:"perl"
    ~start_state:(fun _ -> { continuation = Code })
    ~copy_state:(fun state -> { continuation = state.continuation })
    ~language_data:(Mode.data ~line:"#" ~word_chars:"$" [])
    token
