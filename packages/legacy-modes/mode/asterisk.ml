(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type phase = Basic | Arrow | Extension_name | Priority | Application

type missing_closers = {
  line : Text.t;
  mutable bracket_from : int;
  mutable brace_from : int;
}

type state = {
  mutable phase : phase;
  mutable block_comment : bool;
  (* These flags survive a malformed arrow and may both be set. *)
  mutable extension_same : bool;
  mutable extension_include : bool;
  mutable missing_closers : missing_closers option;
}

let start_state _ =
  {
    phase = Basic;
    block_comment = false;
    extension_same = false;
    extension_include = false;
    missing_closers = None;
  }

let copy_state state = { state with missing_closers = None }
let exten = Mode.text "exten"
let same = Mode.text "same"
let include_ = Mode.text "include"
let ignorepat = Mode.text "ignorepat"
let switch = Mode.text "switch"
let include_command = Mode.text "#include"
let exec_command = Mode.text "#exec"
let equals = Mode.text "="
let arrow = Mode.text "=>"
let comma = Mode.text ","
let two_dashes = Mode.text "--"
let comment_close = Mode.text "--;"
let comment_close_tail = Mode.text "-;"
let double_quote = Mode.text "\""
let single_quote = Mode.text "'"
let close_bracket = Mode.text "]"
let close_brace = Mode.text "}"

(* Sorted and deduplicated for binary search. *)
let applications =
  [|
    "addqueuemember";
    "adsiprog";
    "aelsub";
    "agentlogin";
    "agentmonitoroutgoing";
    "agi";
    "alarmreceiver";
    "amd";
    "answer";
    "authenticate";
    "background";
    "backgrounddetect";
    "bridge";
    "busy";
    "callcompletioncancel";
    "callcompletionrequest";
    "celgenuserevent";
    "changemonitor";
    "chanisavail";
    "channelredirect";
    "chanspy";
    "clearhash";
    "confbridge";
    "congestion";
    "continuewhile";
    "controlplayback";
    "dahdiacceptr2call";
    "dahdibarge";
    "dahdiras";
    "dahdiscan";
    "dahdisendcallreroutingfacility";
    "dahdisendkeypadfacility";
    "datetime";
    "dbdel";
    "dbdeltree";
    "deadagi";
    "dial";
    "dictate";
    "directory";
    "disa";
    "dumpchan";
    "eagi";
    "echo";
    "endwhile";
    "exec";
    "execif";
    "execiftime";
    "exitwhile";
    "extenspy";
    "externalivr";
    "festival";
    "flash";
    "followme";
    "forkcdr";
    "getcpeid";
    "gosub";
    "gosubif";
    "goto";
    "gotoif";
    "gotoiftime";
    "hangup";
    "iax2provision";
    "ices";
    "importvar";
    "incomplete";
    "ivrdemo";
    "jabberjoin";
    "jabberleave";
    "jabbersend";
    "jabbersendgroup";
    "jabberstatus";
    "jack";
    "log";
    "macro";
    "macroexclusive";
    "macroexit";
    "macroif";
    "mailboxexists";
    "meetme";
    "meetmeadmin";
    "meetmechanneladmin";
    "meetmecount";
    "milliwatt";
    "minivmaccmess";
    "minivmdelete";
    "minivmgreet";
    "minivmmwi";
    "minivmnotify";
    "minivmrecord";
    "mixmonitor";
    "monitor";
    "morsecode";
    "mp3player";
    "mset";
    "musiconhold";
    "nbscat";
    "nocdr";
    "noop";
    "odbc";
    "odbcfinish";
    "originate";
    "ospauth";
    "ospfinish";
    "osplookup";
    "ospnext";
    "page";
    "park";
    "parkandannounce";
    "parkedcall";
    "pausemonitor";
    "pausequeuemember";
    "pickup";
    "pickupchan";
    "playback";
    "playtones";
    "privacymanager";
    "proceeding";
    "progress";
    "queue";
    "queuelog";
    "raiseexception";
    "read";
    "readexten";
    "readfile";
    "receivefax";
    "record";
    "removequeuemember";
    "resetcdr";
    "retrydial";
    "return";
    "ringing";
    "sayalpha";
    "saycountedadj";
    "saycountednoun";
    "saycountpl";
    "saydigits";
    "saynumber";
    "sayphonetic";
    "sayunixtime";
    "senddtmf";
    "sendfax";
    "sendimage";
    "sendtext";
    "sendurl";
    "set";
    "setamaflags";
    "setcallerpres";
    "setmusiconhold";
    "sipaddheader";
    "sipdtmfmode";
    "sipremoveheader";
    "skel";
    "slastation";
    "slatrunk";
    "sms";
    "softhangup";
    "speechactivategrammar";
    "speechbackground";
    "speechcreate";
    "speechdeactivategrammar";
    "speechdestroy";
    "speechloadgrammar";
    "speechprocessingsound";
    "speechstart";
    "speechunloadgrammar";
    "stackpop";
    "startmusiconhold";
    "stopmixmonitor";
    "stopmonitor";
    "stopmusiconhold";
    "stopplaytones";
    "system";
    "testclient";
    "testserver";
    "transfer";
    "tryexec";
    "trysystem";
    "unpausemonitor";
    "unpausequeuemember";
    "userevent";
    "verbose";
    "vmauthenticate";
    "vmsayname";
    "voicemail";
    "voicemailmain";
    "wait";
    "waitexten";
    "waitfornoise";
    "waitforring";
    "waitforsilence";
    "waitmusiconhold";
    "waituntil";
    "while";
    "zapateller";
  |]

let is_upper code = code >= Char.code 'A' && code <= Char.code 'Z'

let is_word code =
  is_upper code
  || (code >= Char.code 'a' && code <= Char.code 'z')
  || (code >= Char.code '0' && code <= Char.code '9')
  || code = Char.code '_'

let is_application token =
  let token_length = Text.length token in
  let compare_name name =
    let name_length = String.length name in
    let length = min token_length name_length in
    let rec compare_at index =
      if index = length then Int.compare token_length name_length
      else
        let code = Text.get token index in
        (* Only ASCII word characters and commas reach this comparison. *)
        let lower = if is_upper code then code + 0x20 else code in
        let order = Int.compare lower (Char.code name.[index]) in
        if order = 0 then compare_at (index + 1) else order
    in
    compare_at 0
  in
  let rec search low high =
    if low >= high then false
    else
      let middle = low + ((high - low) / 2) in
      let order = compare_name applications.(middle) in
      if order = 0 then true
      else if order < 0 then search low middle
      else search (middle + 1) high
  in
  search 0 (Array.length applications)

let peek_ascii stream =
  let line = Stream.string stream and position = Stream.pos stream in
  if position < 0 || position >= Text.length line then '\000'
  else
    let code = Text.get line position in
    if code <= 0x7f then Char.chr code else '\000'

let advance stream count = Stream.set_pos stream (Stream.pos stream + count)

let eat_while stream test =
  let line = Stream.string stream in
  let length = Text.length line in
  let rec scan position =
    if position >= 0 && position < length && test (Text.get line position) then
      scan (position + 1)
    else position
  in
  Stream.set_pos stream (scan (Stream.pos stream))

type closer = Bracket | Brace

let skip_through_closer stream state closer =
  let line = Stream.string stream in
  let length = Text.length line and position = Stream.pos stream in
  let cache =
    match state.missing_closers with
    | Some cached as cache when cached.line == line -> cache
    | _ -> None
  in
  let from =
    match cache with
    | None -> length
    | Some cached -> (
        match closer with
        | Bracket -> cached.bracket_from
        | Brace -> cached.brace_from)
  in
  (* A failed search leaves the cursor in place. Remember that suffix so that
     repeated unclosed openers do not each scan the rest of the line. *)
  if position < from then (
    let needle =
      match closer with Bracket -> close_bracket | Brace -> close_brace
    in
    if Stream.skip_to stream needle then advance stream 1
    else
      let cached =
        match cache with
        | Some cached -> cached
        | None -> { line; bracket_from = length; brace_from = length }
      in
      (match closer with
      | Bracket -> cached.bracket_from <- position
      | Brace -> cached.brace_from <- position);
      state.missing_closers <- Some cached)

let comment_token stream state first =
  if first = '-' && Stream.match_string stream comment_close_tail then
    state.block_comment <- false
  else if Stream.skip_to stream comment_close then (
    advance stream 3;
    state.block_comment <- false)
  else Stream.skip_to_end stream;
  Some "comment"

let basic_token stream state =
  let first = peek_ascii stream in
  if not (Stream.eol stream) then advance stream 1;
  if state.block_comment then comment_token stream state first
  else
    match first with
    | ';' ->
        if Stream.match_string stream two_dashes && peek_ascii stream <> '-'
        then state.block_comment <- true
        else Stream.skip_to_end stream;
        Some "comment"
    | '[' ->
        skip_through_closer stream state Bracket;
        Some "header"
    | '"' ->
        ignore (Stream.skip_to stream double_quote);
        Some "string"
    | '\'' ->
        ignore (Stream.skip_to stream single_quote);
        Some "string.special"
    | '$' when peek_ascii stream = '{' ->
        skip_through_closer stream state Brace;
        Some "variableName.special"
    | _ ->
        eat_while stream is_word;
        let word = Stream.current stream in
        if
          first = '#'
          && (Text.equal word include_command || Text.equal word exec_command)
        then (
          Stream.skip_to_end stream;
          Some "strong")
        else if Text.equal word exten then (
          state.phase <- Arrow;
          Some "atom")
        else if Text.equal word same then (
          state.phase <- Arrow;
          state.extension_same <- true;
          Some "atom")
        else if
          Text.equal word include_ || Text.equal word ignorepat
          || Text.equal word switch
        then (
          state.phase <- Arrow;
          state.extension_include <- true;
          Some "atom")
        else None

let is_comma code = code = Char.code ','
let not_comma code = not (is_comma code)
let not_space code = not (Stream.is_whitespace_code_unit code)

let extension_token stream state =
  match state.phase with
  | Basic -> basic_token stream state
  | Arrow ->
      eat_while stream not_space;
      let word = Stream.current stream in
      if Text.equal word equals || Text.equal word arrow then (
        state.phase <- Extension_name;
        Some "strong")
      else (
        state.phase <- Basic;
        Stream.skip_to_end stream;
        Some "error")
  | Extension_name ->
      if state.extension_include then Stream.skip_to_end stream
      else eat_while stream not_comma;
      state.phase <-
        (if state.extension_same then Application
         else if state.extension_include then Basic
         else Priority);
      state.extension_same <- false;
      state.extension_include <- false;
      Some "tag"
  | Priority ->
      state.phase <- Application;
      if not (Stream.eol stream) then advance stream 1;
      eat_while stream not_comma;
      Some "number"
  | Application ->
      eat_while stream is_comma;
      if Text.equal (Stream.current stream) comma then None
      else (
        eat_while stream is_word;
        state.phase <- Basic;
        if is_application (Stream.current stream) then Some "def" else None)

let token stream state =
  let style =
    if Stream.eat_space stream then None else extension_token stream state
  in
  if Option.is_some state.missing_closers && Stream.eol stream then
    state.missing_closers <- None;
  style

let asterisk =
  Mode.Parser.create ~name:"asterisk" ~start_state ~copy_state
    ~language_data:(Mode.data ~line:";" ~block:(";--", "--;") [])
    token
