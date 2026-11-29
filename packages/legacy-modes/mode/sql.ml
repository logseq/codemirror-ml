(* Ported from @codemirror/legacy-modes 6.5.5, mode/sql.js
   (cee55a6909d5497a48960d19ed7d53ce8e5d59a7).
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module S = Mode.Stream
module T = Mode.Text

type support =
  | Odbc_dot_table
  | Decimalless_float
  | Zeroless_float
  | Binary_number
  | Hex_number
  | Double_quote
  | N_char_cast
  | Charset_cast
  | Escape_constant
  | Comment_slash_slash
  | Comment_hash
  | Comment_space_required

type tokenizer =
  | Base
  | Literal of int * bool
  | Escape_constant_literal
  | Comment of int

type alignment = Undecided | Aligned | Indented

type context = {
  close : int;
  indentation : int;
  column : int;
  mutable alignment : alignment;
}

type state = { mutable tokenizer : tokenizer; mutable context : context list }
type hook_result = Decline | Style of string option

module Words = Hashtbl.Make (struct
  type t = T.t

  let equal = T.equal

  let hash word =
    let result = ref 0 in
    for i = 0 to T.length word - 1 do
      result := ((!result * 31) + T.get word i) land 0x3fffffff
    done;
    !result
end)

let words entries =
  let result = Words.create (List.length entries) in
  List.iter (fun word -> Words.replace result (Mode.text word) ()) entries;
  result

type word_properties = { style : string option; accepts_date_literal : bool }

let classify_words ~atoms ~builtin ~keywords ~client ~date_sql =
  let table = Words.create (Words.length keywords + Words.length builtin) in
  let add_style style entries =
    let properties = { style = Some style; accepts_date_literal = false } in
    Words.iter (fun word () -> Words.replace table word properties) entries
  in
  add_style "builtin" client;
  add_style "keyword" keywords;
  add_style "type" builtin;
  add_style "atom" atoms;
  Words.iter
    (fun word () ->
      let style =
        Option.bind (Words.find_opt table word) (fun word -> word.style)
      in
      Words.replace table word { style; accepts_date_literal = true })
    date_sql;
  let longest =
    Words.fold (fun word _ length -> max length (T.length word)) table 0
  in
  (table, longest)

let word_list source = String.split_on_char ' ' source

let sql_keywords =
  "alter and as asc between by count create delete desc distinct drop from \
   group having in insert into is join like not on or order select set table \
   union update values where limit "

let default_builtin =
  words
    (word_list
       "bool boolean bit blob enum long longblob longtext medium mediumblob \
        mediumint mediumtext time timestamp tinyblob tinyint tinytext text \
        bigint int int1 int2 int3 int4 int8 integer float float4 float8 double \
        char varbinary varchar varcharacter precision real date datetime year \
        unsigned signed decimal numeric")

let default_atoms = words [ "false"; "true"; "null" ]
let default_keywords = words (word_list sql_keywords)
let default_dates = words [ "date"; "time"; "timestamp" ]
let empty_words = words []
let c = Char.code
let unit_at text i = if i >= 0 && i < T.length text then T.get text i else -1
let peek stream = unit_at (S.string stream) (S.pos stream)

let next stream =
  let ch = peek stream in
  if ch <> -1 then S.set_pos stream (S.pos stream + 1);
  ch

let eat stream ch =
  if peek stream = ch then (
    ignore (next stream);
    true)
  else false

let char_class chars ch =
  ch >= 0 && ch <= 127 && String.contains chars (Char.chr ch)

let ascii_digit ch = ch >= c '0' && ch <= c '9'

let ascii_letter ch =
  let lower = ch lor 0x20 in
  lower >= c 'a' && lower <= c 'z'

let ascii_word ch = ascii_letter ch || ascii_digit ch || ch = c '_'

let hex ch =
  let lower = ch lor 0x20 in
  ascii_digit ch || (lower >= c 'a' && lower <= c 'f')

let binary ch = ch = c '0' || ch = c '1'
let is_e ch = ch lor 0x20 = c 'e'
let is_quote ch = ch = c '\'' || ch = c '"'
let space ch = ch = c ' '
let line_terminator = function 10 | 13 | 0x2028 | 0x2029 -> true | _ -> false

let rec scan text accepts i =
  let ch = unit_at text i in
  if ch <> -1 && accepts ch then scan text accepts (i + 1) else i

let eat_while stream accepts =
  let start = S.pos stream in
  let stop = scan (S.string stream) accepts start in
  S.set_pos stream stop;
  start <> stop

let quoted_end text quote from =
  let rec find i =
    let ch = unit_at text i in
    if ch = -1 || ch = quote then i else find (i + 1)
  in
  let stop = find from in
  if unit_at text stop = quote then Some (stop + 1) else None

let take_literal stream quote accepts ~nonempty =
  let text = S.string stream and pos = S.pos stream in
  if unit_at text pos <> quote then false
  else
    let stop = scan text accepts (pos + 1) in
    if (nonempty && stop = pos + 1) || unit_at text stop <> quote then false
    else (
      S.set_pos stream (stop + 1);
      true)

let exponent_end text i =
  if is_e (unit_at text i) then
    let first = i + 1 in
    let first =
      if unit_at text first = c '-' || unit_at text first = c '+' then first + 1
      else first
    in
    let stop = scan text ascii_digit first in
    if first = stop then i else stop
  else i

let number stream ~decimalless =
  let text = S.string stream in
  let stop = scan text ascii_digit (S.pos stream) in
  let stop =
    if unit_at text stop = c '.' && ascii_digit (unit_at text (stop + 1)) then
      scan text ascii_digit (stop + 1)
    else stop
  in
  let stop = exponent_end text stop in
  let stop =
    if
      decimalless
      && unit_at text stop = c '.'
      && unit_at text (stop + 1) <> c '.'
    then stop + 1
    else stop
  in
  S.set_pos stream stop

let standard_date stream =
  let text = S.string stream and from = S.pos stream in
  let pos = scan text space from in
  let quote = unit_at text pos in
  if from = pos || not (is_quote quote) then false
  else
    match quoted_end text quote (pos + 1) with
    | Some stop ->
        S.set_pos stream stop;
        true
    | None -> false

let odbc_date stream =
  let text = S.string stream in
  let prefix = scan text space (S.pos stream) in
  let day = unit_at text prefix in
  let tail = unit_at text (prefix + 1) in
  let prefix_end =
    if (day = c 't' && tail = c 's') || (day = c 'T' && tail = c 'S') then
      prefix + 2
    else if char_class "dDtT" day then prefix + 1
    else prefix
  in
  if prefix_end = prefix then false
  else
    let pos = scan text space prefix_end in
    let quote = unit_at text pos in
    if not (is_quote quote) then false
    else
      match quoted_end text quote (pos + 1) with
      | None -> false
      | Some stop ->
          let stop = scan text space stop in
          if unit_at text stop <> c '}' then false
          else (
            S.set_pos stream (stop + 1);
            true)

let token_literal stream state quote escapes =
  let rec loop escaped =
    match next stream with
    | -1 -> ()
    | ch when ch = quote && not escaped -> state.tokenizer <- Base
    | ch -> loop (escapes && (not escaped) && ch = c '\\')
  in
  loop false;
  Some "string"

let token_comment stream state depth =
  let rec loop () =
    let ch = next stream in
    if ch = -1 || line_terminator ch then S.skip_to_end stream
    else if ch = c '/' && eat stream (c '*') then
      state.tokenizer <- Comment (depth + 1)
    else if ch = c '*' && eat stream (c '/') then
      state.tokenizer <- (if depth = 1 then Base else Comment (depth - 1))
    else loop ()
  in
  loop ();
  Some "comment"

let token_identifier quote stream _ =
  let rec loop () =
    match next stream with
    | -1 ->
        S.set_pos stream (S.start stream + 1);
        eat_while stream ascii_word
    | ch when ch = quote && not (eat stream quote) -> true
    | _ -> loop ()
  in
  Style (if loop () then Some "string.special" else None)

let session = Mode.text "session."
let local = Mode.text "local."
let global = Mode.text "global."
let variable_char ch = ascii_word ch || ch = c '$' || ch = c '.'

let token_variable stream _ =
  if eat stream (c '@') then (
    ignore (S.match_string stream session);
    ignore (S.match_string stream local);
    ignore (S.match_string stream global));
  let quote = peek stream in
  let quoted = is_quote quote || quote = 0x60 in
  if quoted then (
    ignore (next stream);
    let text = S.string stream in
    let rec last_quote last i =
      let ch = unit_at text i in
      if ch = -1 || line_terminator ch then last
      else last_quote (if ch = quote then i + 1 else last) (i + 1)
    in
    let start = S.pos stream in
    S.set_pos stream (last_quote start start));
  Style
    (if quoted || eat_while stream variable_char then Some "string.special"
     else None)

let token_client stream _ =
  Style
    (if eat stream (c 'N') then Some "atom"
     else
       let ch = peek stream in
       if ascii_letter ch || char_class ".#!?" ch then (
         ignore (next stream);
         Some "string.special")
       else None)

let default_operator_chars = char_class "*+-%<>!=&|~^/"
let default_brackets = char_class "{}()[]"
let default_punctuation = char_class ";.,:"
let odbc_name ch = ascii_word ch || ch = c '$' || ch = c '#'

let create ?(client = empty_words) ?(atoms = default_atoms)
    ?(builtin = default_builtin) ?(keywords = default_keywords)
    ?(operator_chars = default_operator_chars) ?(support = []) ?(hooks = [])
    ?(date_sql = default_dates) ?(backslash_string_escapes = true)
    ?(brackets = default_brackets) ?(punctuation = default_punctuation) () =
  let enabled feature = List.mem feature support in
  let hex_number = enabled Hex_number
  and binary_number = enabled Binary_number
  and decimalless = enabled Decimalless_float
  and zeroless = enabled Zeroless_float
  and double_quote = enabled Double_quote
  and n_char_cast = enabled N_char_cast
  and charset_cast = enabled Charset_cast
  and escape_constant = enabled Escape_constant
  and comment_slash_slash = enabled Comment_slash_slash
  and comment_hash = enabled Comment_hash
  and comment_space_required = enabled Comment_space_required
  and odbc_dot_table = enabled Odbc_dot_table in
  let begins_string ch = ch = c '\'' || (double_quote && ch = c '"') in
  let vocabulary, longest =
    classify_words ~atoms ~builtin ~keywords ~client ~date_sql
  in
  let token_word stream =
    ignore (eat_while stream ascii_word);
    let word = S.current stream in
    (* Lowercasing preserves at least one unit per code point. This also
       bounds lookups if a custom hook consumed supplementary characters. *)
    if T.length word > 2 * longest then None
    else
      let word = Codemirror_unicode.Case.to_lowercase word in
      match Words.find_opt vocabulary word with
      | Some { accepts_date_literal = true; _ } when standard_date stream ->
          Some "number"
      | Some properties -> properties.style
      | None -> None
  in
  let token_base stream state ch =
    let take_radix prefix accepts =
      let pos = S.pos stream in
      if peek stream lor 0x20 = c prefix then (
        ignore (next stream);
        if eat_while stream accepts then true
        else (
          S.set_pos stream pos;
          false))
      else false
    in
    if
      hex_number
      && ((ch = c '0' && take_radix 'x' hex)
         || ch lor 0x20 = c 'x'
            && take_literal stream (c '\'') hex ~nonempty:false)
    then Some "number"
    else if
      binary_number
      && (ch lor 0x20 = c 'b'
          && take_literal stream (c '\'') binary ~nonempty:true
         || ch = c '0'
            && eat stream (c 'b')
            &&
            (ignore (eat_while stream binary);
             true))
    then Some "number"
    else if ascii_digit ch then (
      number stream ~decimalless;
      Some "number")
    else if
      ch = c '?' && (S.eat_space stream || S.eol stream || eat stream (c ';'))
    then Some "macroName"
    else if begins_string ch then (
      state.tokenizer <- Literal (ch, backslash_string_escapes);
      token_literal stream state ch backslash_string_escapes)
    else if
      ((n_char_cast && ch lor 0x20 = c 'n')
      || charset_cast
         && ch = c '_'
         && ascii_letter (peek stream)
         && eat_while stream (fun ch -> ascii_letter ch || ascii_digit ch))
      && is_quote (peek stream)
    then Some "keyword"
    else if escape_constant && is_e ch && begins_string (peek stream) then (
      state.tokenizer <- Escape_constant_literal;
      Some "keyword")
    else if
      (comment_slash_slash && ch = c '/' && eat stream (c '/'))
      || (comment_hash && ch = c '#')
      || ch = c '-'
         && eat stream (c '-')
         && ((not comment_space_required) || eat stream (c ' '))
    then (
      S.skip_to_end stream;
      Some "comment")
    else if ch = c '/' && eat stream (c '*') then (
      state.tokenizer <- Comment 1;
      token_comment stream state 1)
    else if ch = c '.' then
      if zeroless && eat_while stream ascii_digit then (
        S.set_pos stream (exponent_end (S.string stream) (S.pos stream));
        Some "number")
      else if eat_while stream (( = ) (c '.')) then None
      else if odbc_dot_table && eat_while stream odbc_name then Some "type"
      else None
    else if operator_chars ch then (
      ignore (eat_while stream operator_chars);
      Some "operator")
    else if brackets ch then Some "bracket"
    else if punctuation ch then (
      ignore (eat_while stream punctuation);
      Some "punctuation")
    else if ch = c '{' && odbc_date stream then Some "number"
    else token_word stream
  in
  let align state alignment =
    match state.context with
    | cx :: _ when cx.alignment = Undecided -> cx.alignment <- alignment
    | _ -> ()
  in
  let token stream state =
    if S.sol stream then align state Indented;
    if state.tokenizer = Base && S.eat_space stream then None
    else
      let style =
        match state.tokenizer with
        | Base -> (
            let ch = next stream in
            let result =
              match List.assoc_opt ch hooks with
              | Some hook -> hook stream state
              | None -> Decline
            in
            match result with
            | Style style -> style
            | Decline -> token_base stream state ch)
        | Literal (quote, escapes) -> token_literal stream state quote escapes
        | Escape_constant_literal ->
            let quote = next stream in
            state.tokenizer <- Literal (quote, true);
            token_literal stream state quote true
        | Comment depth -> token_comment stream state depth
      in
      if style <> Some "comment" then (
        align state Aligned;
        if S.pos stream = S.start stream + 1 then
          let ch = unit_at (S.string stream) (S.start stream) in
          if ch = c '(' || ch = c '[' then
            state.context <-
              {
                close = (if ch = c '(' then c ')' else c ']');
                indentation = S.indentation stream;
                column = S.column stream;
                alignment = Undecided;
              }
              :: state.context
          else
            match state.context with
            | cx :: tail when ch = cx.close -> state.context <- tail
            | _ -> ());
      style
  in
  let indent state text_after ~unit_width =
    match state.context with
    | [] -> None
    | cx :: _ ->
        let closing = unit_at text_after 0 = cx.close in
        Some
          (match cx.alignment with
          | Aligned -> cx.column + if closing then 0 else 1
          | Undecided | Indented ->
              cx.indentation + if closing then 0 else unit_width)
  in
  let line =
    if comment_slash_slash then "//" else if comment_hash then "#" else "--"
  in
  let language_data =
    Mode.data ~line ~block:("/*", "*/")
      ~close_brackets:[ "("; "["; "{"; "'"; "\""; "\x60" ]
      []
  in
  Mode.Parser.create ~name:"sql" ~indent ~language_data
    ~start_state:(fun _ -> { tokenizer = Base; context = [] })
      (* The upstream default copies the state record and shares linked contexts. *)
    ~copy_state:(fun state ->
      { tokenizer = state.tokenizer; context = state.context })
    token

let sql ?client ?atoms ?builtin ?keywords ?operator_chars ?support ?hooks
    ?date_sql ?backslash_string_escapes ?brackets ?punctuation () =
  create ?client:(Option.map words client) ?atoms:(Option.map words atoms)
    ?builtin:(Option.map words builtin)
    ?keywords:(Option.map words keywords)
    ?operator_chars ?support ?hooks
    ?date_sql:(Option.map words date_sql)
    ?backslash_string_escapes ?brackets ?punctuation ()

let standard_sql =
  create
    ~keywords:(words (word_list (sql_keywords ^ "begin")))
    ~builtin:default_builtin
    ~atoms:(words (word_list "false true null unknown"))
    ~date_sql:(words (word_list "date time timestamp"))
    ~support:[ Odbc_dot_table; Double_quote; Binary_number; Hex_number ]
    ()

let ms_sql =
  create
    ~client:
      (words
         (word_list
            "$partition binary_checksum checksum connectionproperty \
             context_info current_request_id error_line error_message \
             error_number error_procedure error_severity error_state \
             formatmessage get_filestream_transaction_context getansinull \
             host_id host_name isnull isnumeric min_active_rowversion newid \
             newsequentialid rowcount_big xact_state object_id"))
    ~keywords:
      (words
         (word_list
            (sql_keywords
           ^ "begin trigger proc view index for add constraint key primary \
              foreign collate clustered nonclustered declare exec go if use \
              index holdlock nolock nowait paglock readcommitted \
              readcommittedlock readpast readuncommitted repeatableread \
              rowlock serializable snapshot tablock tablockx updlock with")))
    ~builtin:
      (words
         (word_list
            "bigint numeric bit smallint decimal smallmoney int tinyint money \
             float real char varchar text nchar nvarchar ntext binary \
             varbinary image cursor timestamp hierarchyid uniqueidentifier \
             sql_variant xml table "))
    ~atoms:
      (words
         (word_list
            "is not null like and or in left right between inner outer join \
             all any some cross unpivot pivot exists"))
    ~operator_chars:(char_class "*+-%<>!=^&|/")
    ~brackets:(char_class "{}()") ~punctuation:(char_class ";.,:/")
    ~backslash_string_escapes:false
    ~date_sql:
      (words
         (word_list "date datetimeoffset datetime2 smalldatetime datetime time"))
    ~hooks:[ (64, token_variable) ]
    ()

let my_sql =
  create
    ~client:
      (words
         (word_list
            "charset clear connect edit ego exit go help nopager notee \
             nowarning pager print prompt quit rehash source status system tee"))
    ~keywords:
      (words
         (word_list
            (sql_keywords
           ^ "accessible action add after algorithm all analyze asensitive at \
              authors auto_increment autocommit avg avg_row_length before \
              binary binlog both btree cache call cascade cascaded case \
              catalog_name chain change changed character check checkpoint \
              checksum class_origin client_statistics close coalesce code \
              collate collation collations column columns comment commit \
              committed completion concurrent condition connection consistent \
              constraint contains continue contributors convert cross current \
              current_date current_time current_timestamp current_user cursor \
              data database databases day_hour day_microsecond day_minute \
              day_second deallocate dec declare default delay_key_write \
              delayed delimiter des_key_file describe deterministic dev_pop \
              dev_samp deviance diagnostics directory disable discard \
              distinctrow div dual dumpfile each elseif enable enclosed end \
              ends engine engines enum errors escape escaped even event events \
              every execute exists exit explain extended fast fetch field \
              fields first flush for force foreign found_rows full fulltext \
              function general get global grant grants group group_concat \
              handler hash help high_priority hosts hour_microsecond \
              hour_minute hour_second if ignore ignore_server_ids import index \
              index_statistics infile inner innodb inout insensitive \
              insert_method install interval invoker isolation iterate key \
              keys kill language last leading leave left level limit linear \
              lines list load local localtime localtimestamp lock logs \
              low_priority master master_heartbeat_period \
              master_ssl_verify_server_cert masters match max max_rows \
              maxvalue message_text middleint migrate min min_rows \
              minute_microsecond minute_second mod mode modifies modify mutex \
              mysql_errno natural next no no_write_to_binlog offline offset \
              one online open optimize option optionally out outer outfile \
              pack_keys parser partition partitions password phase plugin \
              plugins prepare preserve prev primary privileges procedure \
              processlist profile profiles purge query quick range read \
              read_write reads real rebuild recover references regexp relaylog \
              release remove rename reorganize repair repeatable replace \
              require resignal restrict resume return returns revoke right \
              rlike rollback rollup row row_format rtree savepoint schedule \
              schema schema_name schemas second_microsecond security sensitive \
              separator serializable server session share show signal slave \
              slow smallint snapshot soname spatial specific sql \
              sql_big_result sql_buffer_result sql_cache sql_calc_found_rows \
              sql_no_cache sql_small_result sqlexception sqlstate sqlwarning \
              ssl start starting starts status std stddev stddev_pop \
              stddev_samp storage straight_join subclass_origin sum suspend \
              table_name table_statistics tables tablespace temporary \
              terminated to trailing transaction trigger triggers truncate \
              uncommitted undo uninstall unique unlock upgrade usage use \
              use_frm user user_resources user_statistics using utc_date \
              utc_time utc_timestamp value variables varying view views \
              warnings when while with work write xa xor year_month zerofill \
              begin do then else loop repeat")))
    ~builtin:
      (words
         (word_list
            "bool boolean bit blob decimal double float long longblob longtext \
             medium mediumblob mediumint mediumtext time timestamp tinyblob \
             tinyint tinytext text bigint int int1 int2 int3 int4 int8 integer \
             float float4 float8 double char varbinary varchar varcharacter \
             precision date datetime year unsigned signed numeric"))
    ~atoms:(words (word_list "false true null unknown"))
    ~operator_chars:(char_class "*+-%<>!=&|^")
    ~date_sql:(words (word_list "date time timestamp"))
    ~support:
      [
        Odbc_dot_table;
        Decimalless_float;
        Zeroless_float;
        Binary_number;
        Hex_number;
        Double_quote;
        N_char_cast;
        Charset_cast;
        Comment_hash;
        Comment_space_required;
      ]
    ~hooks:
      [ (64, token_variable); (96, token_identifier 0x60); (92, token_client) ]
    ()

let maria_db =
  create
    ~client:
      (words
         (word_list
            "charset clear connect edit ego exit go help nopager notee \
             nowarning pager print prompt quit rehash source status system tee"))
    ~keywords:
      (words
         (word_list
            (sql_keywords
           ^ "accessible action add after algorithm all always analyze \
              asensitive at authors auto_increment autocommit avg \
              avg_row_length before binary binlog both btree cache call \
              cascade cascaded case catalog_name chain change changed \
              character check checkpoint checksum class_origin \
              client_statistics close coalesce code collate collation \
              collations column columns comment commit committed completion \
              concurrent condition connection consistent constraint contains \
              continue contributors convert cross current current_date \
              current_time current_timestamp current_user cursor data database \
              databases day_hour day_microsecond day_minute day_second \
              deallocate dec declare default delay_key_write delayed delimiter \
              des_key_file describe deterministic dev_pop dev_samp deviance \
              diagnostics directory disable discard distinctrow div dual \
              dumpfile each elseif enable enclosed end ends engine engines \
              enum errors escape escaped even event events every execute \
              exists exit explain extended fast fetch field fields first flush \
              for force foreign found_rows full fulltext function general \
              generated get global grant grants group group_concat handler \
              hard hash help high_priority hosts hour_microsecond hour_minute \
              hour_second if ignore ignore_server_ids import index \
              index_statistics infile inner innodb inout insensitive \
              insert_method install interval invoker isolation iterate key \
              keys kill language last leading leave left level limit linear \
              lines list load local localtime localtimestamp lock logs \
              low_priority master master_heartbeat_period \
              master_ssl_verify_server_cert masters match max max_rows \
              maxvalue message_text middleint migrate min min_rows \
              minute_microsecond minute_second mod mode modifies modify mutex \
              mysql_errno natural next no no_write_to_binlog offline offset \
              one online open optimize option optionally out outer outfile \
              pack_keys parser partition partitions password persistent phase \
              plugin plugins prepare preserve prev primary privileges \
              procedure processlist profile profiles purge query quick range \
              read read_write reads real rebuild recover references regexp \
              relaylog release remove rename reorganize repair repeatable \
              replace require resignal restrict resume return returns revoke \
              right rlike rollback rollup row row_format rtree savepoint \
              schedule schema schema_name schemas second_microsecond security \
              sensitive separator serializable server session share show \
              shutdown signal slave slow smallint snapshot soft soname spatial \
              specific sql sql_big_result sql_buffer_result sql_cache \
              sql_calc_found_rows sql_no_cache sql_small_result sqlexception \
              sqlstate sqlwarning ssl start starting starts status std stddev \
              stddev_pop stddev_samp storage straight_join subclass_origin sum \
              suspend table_name table_statistics tables tablespace temporary \
              terminated to trailing transaction trigger triggers truncate \
              uncommitted undo uninstall unique unlock upgrade usage use \
              use_frm user user_resources user_statistics using utc_date \
              utc_time utc_timestamp value variables varying view views \
              virtual warnings when while with work write xa xor year_month \
              zerofill begin do then else loop repeat")))
    ~builtin:
      (words
         (word_list
            "bool boolean bit blob decimal double float long longblob longtext \
             medium mediumblob mediumint mediumtext time timestamp tinyblob \
             tinyint tinytext text bigint int int1 int2 int3 int4 int8 integer \
             float float4 float8 double char varbinary varchar varcharacter \
             precision date datetime year unsigned signed numeric"))
    ~atoms:(words (word_list "false true null unknown"))
    ~operator_chars:(char_class "*+-%<>!=&|^")
    ~date_sql:(words (word_list "date time timestamp"))
    ~support:
      [
        Odbc_dot_table;
        Decimalless_float;
        Zeroless_float;
        Binary_number;
        Hex_number;
        Double_quote;
        N_char_cast;
        Charset_cast;
        Comment_hash;
        Comment_space_required;
      ]
    ~hooks:
      [ (64, token_variable); (96, token_identifier 0x60); (92, token_client) ]
    ()

let sqlite =
  create
    ~client:
      (words
         (word_list
            "auth backup bail binary changes check clone databases dbinfo dump \
             echo eqp exit explain fullschema headers help import imposter \
             indexes iotrace limit lint load log mode nullvalue once open \
             output print prompt quit read restore save scanstats schema \
             separator session shell show stats system tables testcase timeout \
             timer trace vfsinfo vfslist vfsname width"))
    ~keywords:
      (words
         (word_list
            (sql_keywords
           ^ "abort action add after all analyze attach autoincrement before \
              begin cascade case cast check collate column commit conflict \
              constraint cross current_date current_time current_timestamp \
              database default deferrable deferred detach each else end escape \
              except exclusive exists explain fail for foreign full glob if \
              ignore immediate index indexed initially inner instead intersect \
              isnull key left limit match natural no notnull null of offset \
              outer plan pragma primary query raise recursive references \
              regexp reindex release rename replace restrict right rollback \
              row savepoint temp temporary then to transaction trigger unique \
              using vacuum view virtual when with without")))
    ~builtin:
      (words
         (word_list
            "bool boolean bit blob decimal double float long longblob longtext \
             medium mediumblob mediumint mediumtext time timestamp tinyblob \
             tinyint tinytext text clob bigint int int2 int8 integer float \
             double char varchar date datetime year unsigned signed numeric \
             real"))
    ~atoms:
      (words (word_list "null current_date current_time current_timestamp"))
    ~operator_chars:(char_class "*+-%<>!=&|/~")
    ~date_sql:(words (word_list "date time timestamp datetime"))
    ~support:[ Decimalless_float; Zeroless_float ]
    ~hooks:
      [
        (64, token_variable);
        (58, token_variable);
        (63, token_variable);
        (36, token_variable);
        (34, token_identifier (c '"'));
        (96, token_identifier 0x60);
      ]
    ()

let cassandra =
  create ~client:empty_words
    ~keywords:
      (words
         (word_list
            "add all allow alter and any apply as asc authorize batch begin by \
             clustering columnfamily compact consistency count create custom \
             delete desc distinct drop each_quorum exists filtering from grant \
             if in index insert into key keyspace keyspaces level limit \
             local_one local_quorum modify nan norecursive nosuperuser not of \
             on one order password permission permissions primary quorum \
             rename revoke schema select set storage superuser table three to \
             token truncate ttl two type unlogged update use user users using \
             values where with writetime"))
    ~builtin:
      (words
         (word_list
            "ascii bigint blob boolean counter decimal double float frozen \
             inet int list map static text timestamp timeuuid tuple uuid \
             varchar varint"))
    ~atoms:(words (word_list "false true infinity NaN"))
    ~operator_chars:(char_class "<=>") ~date_sql:empty_words
    ~support:[ Comment_slash_slash; Decimalless_float ]
    ()

let pl_sql =
  create
    ~client:
      (words
         (word_list
            "appinfo arraysize autocommit autoprint autorecovery autotrace \
             blockterminator break btitle cmdsep colsep compatibility compute \
             concat copycommit copytypecheck define describe echo editfile \
             embedded escape exec execute feedback flagger flush heading \
             headsep instance linesize lno loboffset logsource long \
             longchunksize markup native newpage numformat numwidth pagesize \
             pause pno recsep recsepchar release repfooter repheader \
             serveroutput shiftinout show showmode size spool sqlblanklines \
             sqlcase sqlcode sqlcontinue sqlnumber sqlpluscompatibility \
             sqlprefix sqlprompt sqlterminator suffix tab term termout time \
             timing trimout trimspool ttitle underline verify version wrap"))
    ~keywords:
      (words
         (word_list
            "abort accept access add all alter and any array arraylen as asc \
             assert assign at attributes audit authorization avg base_table \
             begin between binary_integer body boolean by case cast char \
             char_base check close cluster clusters colauth column comment \
             commit compress connect connected constant constraint crash \
             create current currval cursor data_base database date dba \
             deallocate debugoff debugon decimal declare default definition \
             delay delete desc digits dispose distinct do drop else elseif \
             elsif enable end entry escape exception exception_init exchange \
             exclusive exists exit external fast fetch file for force form \
             from function generic goto grant group having identified if \
             immediate in increment index indexes indicator initial initrans \
             insert interface intersect into is key level library like limited \
             local lock log logging long loop master maxextents maxtrans \
             member minextents minus mislabel mode modify multiset new next no \
             noaudit nocompress nologging noparallel not nowait number_base \
             object of off offline on online only open option or order out \
             package parallel partition pctfree pctincrease pctused \
             pls_integer positive positiven pragma primary prior private \
             privileges procedure public raise range raw read rebuild record \
             ref references refresh release rename replace resource restrict \
             return returning returns reverse revoke rollback row rowid \
             rowlabel rownum rows run savepoint schema segment select separate \
             session set share snapshot some space split sql start statement \
             storage subtype successful synonym tabauth table tables \
             tablespace task terminate then to trigger truncate type union \
             unique unlimited unrecoverable unusable update use using validate \
             value values variable view views when whenever where while with \
             work"))
    ~builtin:
      (words
         (word_list
            "abs acos add_months ascii asin atan atan2 average bfile bfilename \
             bigserial bit blob ceil character chartorowid chr clob concat \
             convert cos cosh count dec decode deref dual dump \
             dup_val_on_index empty error exp false float floor found glb \
             greatest hextoraw initcap instr instrb int integer isopen \
             last_day least length lengthb ln lower lpad ltrim lub make_ref \
             max min mlslabel mod months_between natural naturaln nchar nclob \
             new_time next_day nextval nls_charset_decl_len nls_charset_id \
             nls_charset_name nls_initcap nls_lower nls_sort nls_upper nlssort \
             no_data_found notfound null number numeric nvarchar2 nvl others \
             power rawtohex real reftohex round rowcount rowidtochar rowtype \
             rpad rtrim serial sign signtype sin sinh smallint soundex sqlcode \
             sqlerrm sqrt stddev string substr substrb sum sysdate tan tanh \
             to_char text to_date to_label to_multi_byte to_number \
             to_single_byte translate true trunc uid unlogged upper user \
             userenv varchar varchar2 variance varying vsize xml"))
    ~operator_chars:(char_class "*/+-%<>!=~")
    ~date_sql:(words (word_list "date time timestamp"))
    ~support:
      [ Double_quote; N_char_cast; Zeroless_float; Binary_number; Hex_number ]
    ()

let hive =
  create
    ~keywords:
      (words
         (word_list
            "select alter $elem$ $key$ $value$ add after all analyze and \
             archive as asc before between binary both bucket buckets by \
             cascade case cast change cluster clustered clusterstatus \
             collection column columns comment compute concatenate continue \
             create cross cursor data database databases dbproperties deferred \
             delete delimited desc describe directory disable distinct \
             distribute drop else enable end escaped exclusive exists explain \
             export extended external fetch fields fileformat first format \
             formatted from full function functions grant group having \
             hold_ddltime idxproperties if import in index indexes inpath \
             inputdriver inputformat insert intersect into is items join keys \
             lateral left like limit lines load local location lock locks \
             mapjoin materialized minus msck no_drop nocompress not of offline \
             on option or order out outer outputdriver outputformat overwrite \
             partition partitioned partitions percent plus preserve procedure \
             purge range rcfile read readonly reads rebuild recordreader \
             recordwriter recover reduce regexp rename repair replace restrict \
             revoke right rlike row schema schemas semi sequencefile serde \
             serdeproperties set shared show show_database sort sorted ssl \
             statistics stored streamtable table tables tablesample \
             tblproperties temporary terminated textfile then tmp to touch \
             transform trigger unarchive undo union uniquejoin unlock update \
             use using utc utc_tmestamp view when where while with admin \
             authorization char compact compactions conf cube current \
             current_date current_timestamp day decimal defined dependency \
             directories elem_type exchange file following for grouping hour \
             ignore inner interval jar less logical macro minute month more \
             none noscan over owner partialscan preceding pretty principals \
             protection reload rewrite role roles rollup rows second server \
             sets skewed transactions truncate unbounded unset uri user values \
             window year"))
    ~builtin:
      (words
         (word_list
            "bool boolean long timestamp tinyint smallint bigint int float \
             double date datetime unsigned string array struct map uniontype \
             key_type utctimestamp value_type varchar"))
    ~atoms:(words (word_list "false true null unknown"))
    ~operator_chars:(char_class "*+-%<>!=")
    ~date_sql:(words (word_list "date timestamp"))
    ~support:[ Odbc_dot_table; Double_quote; Binary_number; Hex_number ]
    ()

let pg_sql =
  create
    ~client:(words (word_list "source"))
    ~keywords:
      (words
         (word_list
            (sql_keywords
           ^ "a abort abs absent absolute access according action ada add \
              admin after aggregate alias all allocate also alter always \
              analyse analyze and any are array array_agg \
              array_max_cardinality as asc asensitive assert assertion \
              assignment asymmetric at atomic attach attribute attributes \
              authorization avg backward base64 before begin begin_frame \
              begin_partition bernoulli between bigint binary bit bit_length \
              blob blocked bom boolean both breadth by c cache call called \
              cardinality cascade cascaded case cast catalog catalog_name ceil \
              ceiling chain char char_length character character_length \
              character_set_catalog character_set_name character_set_schema \
              characteristics characters check checkpoint class class_origin \
              clob close cluster coalesce cobol collate collation \
              collation_catalog collation_name collation_schema collect column \
              column_name columns command_function command_function_code \
              comment comments commit committed concurrently condition \
              condition_number configuration conflict connect connection \
              connection_name constant constraint constraint_catalog \
              constraint_name constraint_schema constraints constructor \
              contains content continue control conversion convert copy corr \
              corresponding cost count covar_pop covar_samp create cross csv \
              cube cume_dist current current_catalog current_date \
              current_default_transform_group current_path current_role \
              current_row current_schema current_time current_timestamp \
              current_transform_group_for_type current_user cursor cursor_name \
              cycle data database datalink datatype date \
              datetime_interval_code datetime_interval_precision day db \
              deallocate debug dec decimal declare default defaults deferrable \
              deferred defined definer degree delete delimiter delimiters \
              dense_rank depends depth deref derived desc describe descriptor \
              detach detail deterministic diagnostics dictionary disable \
              discard disconnect dispatch distinct dlnewcopy dlpreviouscopy \
              dlurlcomplete dlurlcompleteonly dlurlcompletewrite dlurlpath \
              dlurlpathonly dlurlpathwrite dlurlscheme dlurlserver dlvalue do \
              document domain double drop dump dynamic dynamic_function \
              dynamic_function_code each element else elseif elsif empty \
              enable encoding encrypted end end_frame end_partition endexec \
              enforced enum equals errcode error escape event every except \
              exception exclude excluding exclusive exec execute exists exit \
              exp explain expression extension external extract false family \
              fetch file filter final first first_value flag float floor \
              following for force foreach foreign fortran forward found \
              frame_row free freeze from fs full function functions fusion g \
              general generated get global go goto grant granted greatest \
              group grouping groups handler having header hex hierarchy hint \
              hold hour id identity if ignore ilike immediate immediately \
              immutable implementation implicit import in include including \
              increment indent index indexes indicator info inherit inherits \
              initially inline inner inout input insensitive insert instance \
              instantiable instead int integer integrity intersect \
              intersection interval into invoker is isnull isolation join k \
              key key_member key_type label lag language large last last_value \
              lateral lead leading leakproof least left length level library \
              like like_regex limit link listen ln load local localtime \
              localtimestamp location locator lock locked log logged loop \
              lower m map mapping match matched materialized max \
              max_cardinality maxvalue member merge message message_length \
              message_octet_length message_text method min minute minvalue mod \
              mode modifies module month more move multiset mumps name names \
              namespace national natural nchar nclob nesting new next nfc nfd \
              nfkc nfkd nil no none normalize normalized not nothing notice \
              notify notnull nowait nth_value ntile null nullable nullif nulls \
              number numeric object occurrences_regex octet_length octets of \
              off offset oids old on only open operator option options or \
              order ordering ordinality others out outer output over overlaps \
              overlay overriding owned owner p pad parallel parameter \
              parameter_mode parameter_name parameter_ordinal_position \
              parameter_specific_catalog parameter_specific_name \
              parameter_specific_schema parser partial partition pascal \
              passing passthrough password path percent percent_rank \
              percentile_cont percentile_disc perform period permission \
              pg_context pg_datatype_name pg_exception_context \
              pg_exception_detail pg_exception_hint placing plans pli policy \
              portion position position_regex power precedes preceding \
              precision prepare prepared preserve primary print_strict_params \
              prior privileges procedural procedure procedures program public \
              publication query quote raise range rank read reads real \
              reassign recheck recovery recursive ref references referencing \
              refresh regr_avgx regr_avgy regr_count regr_intercept regr_r2 \
              regr_slope regr_sxx regr_sxy regr_syy reindex relative release \
              rename repeatable replace replica requiring reset respect \
              restart restore restrict result result_oid return \
              returned_cardinality returned_length returned_octet_length \
              returned_sqlstate returning returns reverse revoke right role \
              rollback rollup routine routine_catalog routine_name \
              routine_schema routines row row_count row_number rows rowtype \
              rule savepoint scale schema schema_name schemas scope \
              scope_catalog scope_name scope_schema scroll search second \
              section security select selective self sensitive sequence \
              sequences serializable server server_name session session_user \
              set setof sets share show similar simple size skip slice \
              smallint snapshot some source space specific specific_name \
              specifictype sql sqlcode sqlerror sqlexception sqlstate \
              sqlwarning sqrt stable stacked standalone start state statement \
              static statistics stddev_pop stddev_samp stdin stdout storage \
              strict strip structure style subclass_origin submultiset \
              subscription substring substring_regex succeeds sum symmetric \
              sysid system system_time system_user t table table_name tables \
              tablesample tablespace temp template temporary text then ties \
              time timestamp timezone_hour timezone_minute to token \
              top_level_count trailing transaction transaction_active \
              transactions_committed transactions_rolled_back transform \
              transforms translate translate_regex translation treat trigger \
              trigger_catalog trigger_name trigger_schema trim trim_array true \
              truncate trusted type types uescape unbounded uncommitted under \
              unencrypted union unique unknown unlink unlisten unlogged \
              unnamed unnest until untyped update upper uri usage use_column \
              use_variable user user_defined_type_catalog \
              user_defined_type_code user_defined_type_name \
              user_defined_type_schema using vacuum valid validate validator \
              value value_of values var_pop var_samp varbinary varchar \
              variable_conflict variadic varying verbose version versioning \
              view views volatile warning when whenever where while whitespace \
              width_bucket window with within without work wrapper write xml \
              xmlagg xmlattributes xmlbinary xmlcast xmlcomment xmlconcat \
              xmldeclaration xmldocument xmlelement xmlexists xmlforest \
              xmliterate xmlnamespaces xmlparse xmlpi xmlquery xmlroot \
              xmlschema xmlserialize xmltable xmltext xmlvalidate year yes \
              zone")))
    ~builtin:
      (words
         (word_list
            "bigint int8 bigserial serial8 bit varying varbit boolean bool box \
             bytea character char varchar cidr circle date double precision \
             float8 inet integer int int4 interval json jsonb line lseg \
             macaddr macaddr8 money numeric decimal path pg_lsn point polygon \
             real float4 smallint int2 smallserial serial2 serial serial4 text \
             time without zone with timetz timestamp timestamptz tsquery \
             tsvector txid_snapshot uuid xml"))
    ~atoms:(words (word_list "false true null unknown"))
    ~operator_chars:(char_class "*/+-%<>!=&|^#@?~")
    ~backslash_string_escapes:false
    ~date_sql:(words (word_list "date time timestamp"))
    ~support:
      [
        Odbc_dot_table;
        Decimalless_float;
        Zeroless_float;
        Binary_number;
        Hex_number;
        N_char_cast;
        Charset_cast;
        Escape_constant;
      ]
    ()

let gql =
  create
    ~keywords:
      (words
         (word_list
            "ancestor and asc by contains desc descendant distinct from group \
             has in is limit offset on order select superset where"))
    ~atoms:(words (word_list "false true"))
    ~builtin:
      (words
         (word_list
            "blob datetime first key __key__ string integer double boolean null"))
    ~operator_chars:(char_class "*+-%<>!=") ()

let gp_sql =
  create
    ~client:(words (word_list "source"))
    ~keywords:
      (words
         (word_list
            "abort absolute access action active add admin after aggregate all \
             also alter always analyse analyze and any array as asc assertion \
             assignment asymmetric at authorization backward before begin \
             between bigint binary bit boolean both by cache called cascade \
             cascaded case cast chain char character characteristics check \
             checkpoint class close cluster coalesce codegen collate column \
             comment commit committed concurrency concurrently configuration \
             connection constraint constraints contains content continue \
             conversion copy cost cpu_rate_limit create createdb \
             createexttable createrole createuser cross csv cube current \
             current_catalog current_date current_role current_schema \
             current_time current_timestamp current_user cursor cycle data \
             database day deallocate dec decimal declare decode default \
             defaults deferrable deferred definer delete delimiter delimiters \
             deny desc dictionary disable discard distinct distributed do \
             document domain double drop dxl each else enable encoding \
             encrypted end enum errors escape every except exchange exclude \
             excluding exclusive execute exists explain extension external \
             extract false family fetch fields filespace fill filter first \
             float following for force foreign format forward freeze from full \
             function global grant granted greatest group group_id grouping \
             handler hash having header hold host hour identity if ignore \
             ilike immediate immutable implicit in including inclusive \
             increment index indexes inherit inherits initially inline inner \
             inout input insensitive insert instead int integer intersect \
             interval into invoker is isnull isolation join key language large \
             last leading least left level like limit list listen load local \
             localtime localtimestamp location lock log login mapping master \
             match maxvalue median merge minute minvalue missing mode modifies \
             modify month move name names national natural nchar new newline \
             next no nocreatedb nocreateexttable nocreaterole nocreateuser \
             noinherit nologin none noovercommit nosuperuser not nothing \
             notify notnull nowait null nullif nulls numeric object of off \
             offset oids old on only operator option options or order ordered \
             others out outer over overcommit overlaps overlay owned owner \
             parser partial partition partitions passing password percent \
             percentile_cont percentile_disc placing plans position preceding \
             precision prepare prepared preserve primary prior privileges \
             procedural procedure protocol queue quote randomly range read \
             readable reads real reassign recheck recursive ref references \
             reindex reject relative release rename repeatable replace replica \
             reset resource restart restrict returning returns revoke right \
             role rollback rollup rootpartition row rows rule savepoint \
             scatter schema scroll search second security segment select \
             sequence serializable session session_user set setof sets share \
             show similar simple smallint some split sql stable standalone \
             start statement statistics stdin stdout storage strict strip \
             subpartition subpartitions substring superuser symmetric sysid \
             system table tablespace temp template temporary text then \
             threshold ties time timestamp to trailing transaction treat \
             trigger trim true truncate trusted type unbounded uncommitted \
             unencrypted union unique unknown unlisten until update user using \
             vacuum valid validation validator value values varchar variadic \
             varying verbose version view volatile web when where whitespace \
             window with within without work writable write xml xmlattributes \
             xmlconcat xmlelement xmlexists xmlforest xmlparse xmlpi xmlroot \
             xmlserialize year yes zone"))
    ~builtin:
      (words
         (word_list
            "bigint int8 bigserial serial8 bit varying varbit boolean bool box \
             bytea character char varchar cidr circle date double precision \
             float float8 inet integer int int4 interval json jsonb line lseg \
             macaddr macaddr8 money numeric decimal path pg_lsn point polygon \
             real float4 smallint int2 smallserial serial2 serial serial4 text \
             time without zone with timetz timestamp timestamptz tsquery \
             tsvector txid_snapshot uuid xml"))
    ~atoms:(words (word_list "false true null unknown"))
    ~operator_chars:(char_class "*+-%<>!=&|^/#@?~")
    ~date_sql:(words (word_list "date time timestamp"))
    ~support:
      [
        Odbc_dot_table;
        Decimalless_float;
        Zeroless_float;
        Binary_number;
        Hex_number;
        N_char_cast;
        Charset_cast;
      ]
    ()

let spark_sql =
  create
    ~keywords:
      (words
         (word_list
            "add after all alter analyze and anti archive array as asc at \
             between bucket buckets by cache cascade case cast change clear \
             cluster clustered codegen collection column columns comment \
             commit compact compactions compute concatenate cost create cross \
             cube current current_date current_timestamp database databases \
             data dbproperties defined delete delimited deny desc describe dfs \
             directories distinct distribute drop else end escaped except \
             exchange exists explain export extended external false fields \
             fileformat first following for format formatted from full \
             function functions global grant group grouping having if ignore \
             import in index indexes inner inpath inputformat insert intersect \
             interval into is items join keys last lateral lazy left like \
             limit lines list load local location lock locks logical macro map \
             minus msck natural no not null nulls of on optimize option \
             options or order out outer outputformat over overwrite partition \
             partitioned partitions percent preceding principals purge range \
             recordreader recordwriter recover reduce refresh regexp rename \
             repair replace reset restrict revoke right rlike role roles \
             rollback rollup row rows schema schemas select semi separated \
             serde serdeproperties set sets show skewed sort sorted start \
             statistics stored stratify struct table tables tablesample \
             tblproperties temp temporary terminated then to touch transaction \
             transactions transform true truncate unarchive unbounded uncache \
             union unlock unset use using values view when where window with"))
    ~builtin:
      (words
         (word_list
            "tinyint smallint int bigint boolean float double string binary \
             timestamp decimal array map struct uniontype delimited serde \
             sequencefile textfile rcfile inputformat outputformat"))
    ~atoms:(words (word_list "false true null"))
    ~operator_chars:(char_class "*/+-%<>!=~&|^")
    ~date_sql:(words (word_list "date time timestamp"))
    ~support:[ Odbc_dot_table; Double_quote; Zeroless_float ]
    ()

let esper =
  create
    ~client:(words (word_list "source"))
    ~keywords:
      (words
         (word_list
            "alter and as asc between by count create delete desc distinct \
             drop from group having in insert into is join like not on or \
             order select set table union update values where limit after all \
             and as at asc avedev avg between by case cast coalesce count \
             create current_timestamp day days delete define desc distinct \
             else end escape events every exists false first from full group \
             having hour hours in inner insert instanceof into irstream is \
             istream join last lastweekday left limit like max match_recognize \
             matches median measures metadatasql min minute minutes msec \
             millisecond milliseconds not null offset on or order outer output \
             partition pattern prev prior regexp retain-union \
             retain-intersection right rstream sec second seconds select set \
             some snapshot sql stddev sum then true unidirectional until \
             update variable weekday when where window"))
    ~builtin:empty_words
    ~atoms:(words (word_list "false true null"))
    ~operator_chars:(char_class "*+-%<>!=&|^/#@?~")
    ~date_sql:(words (word_list "time"))
    ~support:[ Decimalless_float; Zeroless_float; Binary_number; Hex_number ]
    ()
