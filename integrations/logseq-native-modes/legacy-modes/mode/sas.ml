(* Ported from @codemirror/legacy-modes at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7, mode/sas.js.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Single | Double

type state = {
  mutable in_data_step : bool;
  mutable in_proc : bool;
  mutable in_macro : bool;
  mutable next_word : bool;
  mutable quote : quote option;
  mutable in_comment : bool;
}

type scope = Data_step | Proc | Macro | Data_and_proc | Everywhere
type entry = { style : string; scope : scope }

let words, max_word_length =
  let words = Hashtbl.create 768 in
  let max_length = ref 0 in
  let define scope style spellings =
    let entry = { style; scope } in
    String.split_on_char ' ' spellings
    |> List.iter (fun word ->
        if word <> "" then (
          Hashtbl.replace words word entry;
          max_length := max !max_length (String.length word)))
  in
  (* Definitions retain their source order because later entries replace earlier ones. *)
  define Data_step "def" "stack pgm view source debug nesting nolist";
  define Data_step "def" "if while until for do do; end end; then else cancel";
  define Data_step "def" "label format _n_ _error_";
  define Data_step "def"
    "ALTER BUFNO BUFSIZE CNTLLEV COMPRESS DLDMGACTION ENCRYPT ENCRYPTKEY \
     EXTENDOBSCOUNTER GENMAX GENNUM INDEX LABEL OBSBUF OUTREP PW PWREQ READ \
     REPEMPTY REPLACE REUSE ROLE SORTEDBY SPILL TOBSNO TYPE WRITE FILECLOSE \
     FIRSTOBS IN OBS POINTOBS WHERE WHEREUP IDXNAME IDXWHERE DROP KEEP RENAME";
  define Data_step "def"
    "filevar finfo finv fipname fipnamel fipstate first firstobs floor";
  define Data_step "def"
    "varfmt varinfmt varlabel varlen varname varnum varray varrayx vartype \
     verify vformat vformatd vformatdx vformatn vformatnx vformatw vformatwx \
     vformatx vinarray vinarrayx vinformat vinformatd vinformatdx vinformatn \
     vinformatnx vinformatw vinformatwx vinformatx vlabel vlabelx vlength \
     vlengthx vname vnamex vnferr vtype vtypex weekday";
  define Data_step "def" "zipfips zipname zipnamel zipstate";
  define Data_step "def" "put putc putn";
  define Data_step "builtin" "data run";
  define Proc "def" "data";
  define Macro "def" "%if %end %end; %else %else; %do %do; %then";
  define Everywhere "builtin"
    "proc run; quit; libname filename %macro %mend option options";
  define Everywhere "def" "footnote title libname ods";
  define Everywhere "def" "%let %put %global %sysfunc %eval";
  define Everywhere "variable"
    "&sysbuffr &syscc &syscharwidth &syscmd &sysdate &sysdate9 &sysday \
     &sysdevic &sysdmg &sysdsn &sysencoding &sysenv &syserr &syserrortext \
     &sysfilrc &syshostname &sysindex &sysinfo &sysjobid &syslast &syslckrc \
     &syslibrc &syslogapplname &sysmacroname &sysmenv &sysmsg &sysncpu \
     &sysodspath &sysparm &syspbuff &sysprocessid &sysprocessname &sysprocname \
     &sysrc &sysscp &sysscpl &sysscpl &syssite &sysstartid &sysstartname \
     &systcpiphostname &systime &sysuserid &sysver &sysvlong &sysvlong4 \
     &syswarningtext";
  define Everywhere "def" "source2 nosource2 page pageno pagesize";
  define Data_and_proc "def"
    "_all_ _character_ _cmd_ _freq_ _i_ _infile_ _last_ _msg_ _null_ _numeric_ \
     _temporary_ _type_ abort abs addr adjrsq airy alpha alter altlog altprint \
     and arcos array arsin as atan attrc attrib attrn authserver autoexec \
     awscontrol awsdef awsmenu awsmenumerge awstitle backward band base \
     betainv between blocksize blshift bnot bor brshift bufno bufsize bxor by \
     byerr byline byte calculated call cards cards4 catcache cbufno cdf ceil \
     center cexist change chisq cinv class cleanup close cnonct cntllev \
     coalesce codegen col collate collin column comamid comaux1 comaux2 comdef \
     compbl compound compress config continue convert cos cosh cpuid create \
     cross crosstab css curobs cv daccdb daccdbsl daccsl daccsyd dacctab dairy \
     datalines datalines4 datejul datepart datetime day dbcslang dbcstype \
     dclose ddfm ddm delete delimiter depdb depdbsl depsl depsyd deptab \
     dequote descending descript design= device dflang dhms dif digamma dim \
     dinfo display distinct dkricond dkrocond dlm dnum do dopen doptname \
     doptnum dread drop dropnote dsname dsnferr echo else emaildlg emailid \
     emailpw emailserver emailsys encrypt end endsas engine eof eov erf erfc \
     error errorcheck errors exist exp fappend fclose fcol fdelete feedback \
     fetch fetchobs fexist fget file fileclose fileexist filefmt filename \
     fileref fmterr fmtsearch fnonct fnote font fontalias  fopen foptname \
     foptnum force formatted formchar formdelim formdlim forward fpoint fpos \
     fput fread frewind frlen from fsep fuzz fwrite gaminv gamma getoption \
     getvarc getvarn go goto group gwindow hbar hbound helpenv helploc hms \
     honorappearance hosthelp hostprint hour hpct html hvar ibessel ibr id if \
     index indexc indexw initcmd initstmt inner input inputc inputn inr insert \
     int intck intnx into intrr invaliddata irr is jbessel join juldate keep \
     kentb kurtosis label lag last lbound leave left length levels lgamma lib \
     library libref line linesize link list log log10 log2 logpdf logpmf \
     logsdf lostcard lowcase lrecl ls macro macrogen maps mautosource max \
     maxdec maxr mdy mean measures median memtype merge merror min minute \
     missing missover mlogic mod mode model modify month mopen mort mprint \
     mrecall msglevel msymtabmax mvarsize myy n nest netpv new news nmiss no \
     nobatch nobs nocaps nocardimage nocenter nocharcode nocmdmac nocol nocum \
     nodate nodbcs nodetails nodmr nodms nodmsbatch nodup nodupkey \
     noduplicates noechoauto noequals noerrorabend noexitwindows nofullstimer \
     noicon noimplmac noint nolist noloadlist nomiss nomlogic nomprint \
     nomrecall nomsgcase nomstored nomultenvappl nonotes nonumber noobs noovp \
     nopad nopercent noprint noprintinit normal norow norsasuser nosetinit  \
     nosplash nosymbolgen note notes notitle notitles notsorted noverbose \
     noxsync noxwait npv null number numkeys nummousekeys nway obs  on \
     open     order ordinal otherwise out outer outp= output over ovp p(1 5 10 \
     25 50 75 90 95 99) pad pad2  paired parm parmcards path pathdll pathname \
     pdf peek peekc pfkey pmf point poisson poke position printer probbeta \
     probbnml probchi probf probgam probhypr probit probnegb probnorm probsig \
     probt procleave prt ps  pw pwreq qtr quote r ranbin rancau random ranexp \
     rangam range ranks rannor ranpoi rantbl rantri ranuni rcorr read recfm \
     register regr remote remove rename repeat repeated replace resolve retain \
     return reuse reverse rewind right round rsquare rtf rtrace rtraceloc s s2 \
     samploc sasautos sascontrol sasfrscr sasmsg sasmstore sasscript sasuser \
     saving scan sdf second select selection separated seq serror set setcomm \
     setot sign simple sin sinh siteinfo skewness skip sle sls sortedby \
     sortpgm sortseq sortsize soundex spedis splashlocation split spool sqrt \
     start std stderr stdin stfips stimer stname stnamel stop stopover sub \
     subgroup subpopn substr sum sumwgt symbol symbolgen symget symput sysget \
     sysin sysleave sysmsg sysparm sysprint sysprintfont sysprod sysrc system \
     t table tables tan tanh tapeclose tbufsize terminal test then timepart \
     tinv  tnonct to today tol tooldef totper transformout translate trantab \
     tranwrd trigamma trim trimn trunc truncover type unformatted uniform \
     union until upcase update user usericon uss validate value var  weight \
     when where while wincharset window work workinit workterm write wsum \
     xsync xwait yearcutoff yes yyq  min max";
  define Data_and_proc "operator" "and not";
  (words, !max_length)

let code line pos =
  if pos >= 0 && pos < Text.length line then Text.get line pos else -1

let peek stream = code (Stream.string stream) (Stream.pos stream)

let take stream =
  let unit = peek stream in
  if unit <> -1 then Stream.set_pos stream (Stream.pos stream + 1);
  unit

let accept stream unit =
  if peek stream = unit then (
    Stream.set_pos stream (Stream.pos stream + 1);
    true)
  else false

let rec scan line test pos =
  let unit = code line pos in
  if unit <> -1 && test unit then scan line test (pos + 1) else pos

let eat_while stream test =
  Stream.set_pos stream (scan (Stream.string stream) test (Stream.pos stream))

let digit n = n >= 0x30 && n <= 0x39
let octal n = n >= 0x30 && n <= 0x37

let hex n =
  let lower = n lor 0x20 in
  digit n || (lower >= 0x61 && lower <= 0x66)

let word_char n =
  (n >= 0x41 && n <= 0x5a) || (n >= 0x61 && n <= 0x7a) || n = 0x5f || digit n

let word_suffix_char n = word_char n || n = 0x25 || n = 0x26 || n = 0x3b

let numeric_prefix stream first =
  let line = Stream.string stream in
  let pos = Stream.pos stream in
  if first = 0x30 then (
    let next = code line pos in
    let after = code line (pos + 1) in
    if (next = 0x78 || next = 0x58) && hex after then
      Stream.set_pos stream (scan line hex (pos + 1))
    else if next = 0x30 && octal after then
      Stream.set_pos stream (scan line octal (pos + 1)))
  else if first <> 0x2e || digit (code line pos) then (
    eat_while stream digit;
    if first <> 0x2e && accept stream 0x2e then eat_while stream digit;
    let pos = Stream.pos stream in
    let exponent = code line pos in
    if exponent = 0x65 || exponent = 0x45 then
      let sign = code line (pos + 1) in
      let start = pos + if sign = 0x2b || sign = 0x2d then 2 else 1 in
      if digit (code line start) then
        Stream.set_pos stream (scan line digit start))

let symbol_pair first second =
  (second = 0x3d && (first = 0x3c || first = 0x3e || first = 0x21))
  || (first = 0x3c && second = 0x3e)

let operator_word first second =
  (* eq, lt, le, gt, ge, in, ne, or *)
  match (first, second) with
  | 0x65, 0x71
  | 0x6c, (0x74 | 0x65)
  | 0x67, (0x74 | 0x65)
  | 0x69, 0x6e
  | 0x6e, 0x65
  | 0x6f, 0x72 ->
      true
  | _ -> false

let operator = function
  | 0x3d | 0x28 | 0x3a | 0x29 | 0x2c | 0x7b | 0x7d | 0x2a | 0x3c | 0x3e | 0x2b
  | 0x2d | 0x2f | 0x5e | 0x5b | 0x5d ->
      true
  | _ -> false

let star = Mode.text "*"
let single_quote = Mode.text "'"
let double_quote = Mode.text "\""
let space = Mode.text " "

let continue_comment stream state first =
  if first = 0x2a && accept stream 0x2f then state.in_comment <- false
  else if Stream.skip_to stream star then (
    ignore (take stream);
    if accept stream 0x2f then state.in_comment <- false)
  else Stream.skip_to_end stream;
  Some "comment"

let continue_string stream state first quote =
  let delimiter, literal =
    match quote with
    | Single -> (0x27, single_quote)
    | Double -> (0x22, double_quote)
  in
  if first = delimiter then state.quote <- None
  else if Stream.skip_to stream literal then (
    ignore (take stream);
    state.quote <- None)
  else Stream.skip_to_end stream;
  Some "string"

let lowercase_ascii n =
  if n >= 0x41 && n <= 0x5a then Char.chr (n + 0x20) else Char.chr n

let spelling line first from stop =
  let length = 1 + stop - from in
  (* The suffix is ASCII. Of the non-ASCII initial code units, only Kelvin
     sign lowercases to a single ASCII character under ECMAScript casing. *)
  let first = if first = 0x212a then 0x6b else first in
  if length > max_word_length || not (word_suffix_char first) then ""
  else
    String.init length (fun index ->
        lowercase_ascii
          (if index = 0 then first else Text.get line (from + index - 1)))

let available active = function
  | { scope = Everywhere; _ } -> true
  | { scope = Data_and_proc; _ } -> active = Data_step || active = Proc
  | { scope; _ } -> scope = active

let run_space_semicolon stream =
  let line = Stream.string stream in
  let pos = Stream.pos stream in
  if
    code line pos = 0x72
    && code line (pos + 1) = 0x75
    && code line (pos + 2) = 0x6e
    && Stream.is_whitespace_code_unit (code line (pos + 3))
    && code line (pos + 4) = 0x3b
  then (
    Stream.set_pos stream (pos + 5);
    true)
  else false

let data_style stream state word entry =
  if not state.in_data_step then None
  else if word = "run;" || run_space_semicolon stream then (
    state.in_data_step <- false;
    Some "builtin"
    (* The source consumes the next code unit even when it is not a period. *))
  else if take stream = 0x2e then
    let after = peek stream in
    (* The source tests /\w/ on undefined at end of line. *)
    Some
      (if after = -1 || word_char after then "variableName.special"
       else "variable")
  else
    match entry with
    | Some entry when available Data_step entry ->
        Stream.set_pos stream
          (min
             (Text.length (Stream.string stream))
             (Stream.start stream + String.length word));
        Some entry.style
    | _ -> None

let proc_style stream state word entry =
  if not state.in_proc then None
  else if word = "run;" || word = "quit;" then (
    state.in_proc <- false;
    Some "builtin")
  else
    match entry with
    | Some entry when available Proc entry ->
        eat_while stream word_char;
        Some entry.style
    | _ -> None

let macro_style stream state word entry =
  if word = "%mend" then (
    ignore (accept stream 0x3b);
    state.in_macro <- false;
    Some "builtin")
  else
    match entry with
    | Some entry when available Macro entry ->
        eat_while stream word_char;
        Some entry.style
    | _ -> Some "atom"

let keyword_style stream state word = function
  | None -> None
  | Some entry -> (
      Stream.back_up stream 1;
      eat_while stream word_char;
      match word with
      | "data" when peek stream <> 0x3d ->
          state.in_data_step <- true;
          state.next_word <- true;
          Some "builtin"
      | "proc" ->
          state.in_proc <- true;
          state.next_word <- true;
          Some "builtin"
      | "%macro" ->
          state.in_macro <- true;
          state.next_word <- true;
          Some "builtin"
      | "footnote" ->
          let next = peek stream in
          if next >= 0x31 && next <= 0x39 then ignore (take stream);
          Some "def"
      | _ when entry.scope = Everywhere -> Some entry.style
      | _ -> None)

let read_word stream state first =
  let line = Stream.string stream in
  let from = Stream.pos stream in
  let rec find pos reference =
    let next = code line pos in
    if word_suffix_char next then find (pos + 1) (reference || next = 0x26)
    else (pos, reference)
  in
  (* Concatenating the upstream regexp match array gives exactly its single
     matched suffix. A two-letter operator may already have skipped a unit. *)
  let stop, reference = find from (first = 0x26) in
  Stream.set_pos stream stop;
  if stop > from && reference then Some "variable"
  else if state.next_word then (
    if peek stream = 0x2e then ignore (Stream.skip_to stream space);
    state.next_word <- false;
    Some "variableName.special")
  else
    let word = spelling line first from stop in
    let entry = Hashtbl.find_opt words word in
    match data_style stream state word entry with
    | Some _ as style -> style
    | None -> (
        match proc_style stream state word entry with
        | Some _ as style -> style
        | None when state.in_macro -> macro_style stream state word entry
        | None -> keyword_style stream state word entry)

let token stream state =
  if Stream.eat_space stream then None
  else
    let first = take stream in
    if first = -1 then None
    else if first = 0x2f && accept stream 0x2a then (
      state.in_comment <- true;
      Some "comment")
    else if state.in_comment then continue_comment stream state first
    else if first = 0x2a && Stream.column stream = Stream.indentation stream
    then (
      Stream.skip_to_end stream;
      Some "comment")
    else
      match state.quote with
      | Some quote -> continue_string stream state first quote
      | None when first = 0x22 || first = 0x27 ->
          state.quote <- Some (if first = 0x22 then Double else Single);
          Some "string"
      | None when digit first || first = 0x2e ->
          numeric_prefix stream first;
          Some "number"
      | None ->
          let next = peek stream in
          if symbol_pair first next then (
            ignore (take stream);
            Some "operator")
          else if operator_word first next then (
            ignore (take stream);
            (* Both letters are consumed even without the required space. *)
            if peek stream = 0x20 then Some "operator"
            else read_word stream state first)
          else if operator first then Some "operator"
          else read_word stream state first

let sas =
  Mode.Parser.create ~name:"sas"
    ~language_data:(Mode.data ~block:("/*", "*/") [])
    ~start_state:(fun _ ->
      {
        in_data_step = false;
        in_proc = false;
        in_macro = false;
        next_word = false;
        quote = None;
        in_comment = false;
      })
    ~copy_state:(fun state -> { state with quote = state.quote })
    token
