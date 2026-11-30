(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type phase = Base | Comment | Unparsed

type state = {
  mutable phase : phase;
  mutable before_params : bool;
  mutable in_params : bool;
}

let start_state _ = { phase = Base; before_params = false; in_params = false }

let copy_state { phase; before_params; in_params } =
  { phase; before_params; in_params }

let at line index = if index < Text.length line then Text.get line index else -1

let rec skip_while line index keep =
  let unit = at line index in
  if unit >= 0 && keep unit then skip_while line (index + 1) keep else index

let digit unit = unit >= 48 && unit <= 57

let word unit =
  digit unit || unit = 95
  || (unit >= 65 && unit <= 90)
  || (unit >= 97 && unit <= 122)

let operator = function
  | 33 | 37 | 38 | 42 | 43 | 45 | 47 | 60 | 61 | 62 | 63 | 94 | 124 -> true
  | _ -> false

let identifier_unit unit = word unit || unit = 36 || unit = 46 || unit = 58
let base_word_unit unit = word unit || unit = 36 || unit = 123 || unit = 125
let number_unit unit = word unit || unit = 46

let variable_unit unit =
  unit <> 44 && unit <> 40 && unit <> 41
  && not (Stream.is_whitespace_code_unit unit)

let dot_unit = function -1 | 10 | 13 | 0x2028 | 0x2029 -> false | _ -> true

let lowercase_word_unit = function
  (* The Kelvin sign is the only non-ASCII character whose ECMAScript
     lowercase can contribute to a hit in these ASCII dictionaries. *)
  | 0x212a -> 107
  | unit when unit >= 65 && unit <= 90 -> unit + 32
  | unit -> unit

let word_bucket lead length = lead lxor (length * 17) land 255

let compile_words words =
  let buckets = Array.make 256 [] in
  let longest = ref 0 in
  String.split_on_char ' ' words
  |> List.iter (fun word ->
      let length = String.length word in
      let lead = if word.[0] = '$' && length > 1 then word.[1] else word.[0] in
      let bucket = word_bucket (Char.code lead) length in
      longest := max !longest length;
      buckets.(bucket) <- word :: buckets.(bucket));
  let longest = !longest in
  fun line start stop ->
    let length = stop - start in
    if length <= 0 || length > longest then false
    else
      let lead = Text.get line start in
      let lead =
        if lead = 36 && length > 1 then Text.get line (start + 1) else lead
      in
      let bucket = word_bucket (lowercase_word_unit lead) length in
      let rec equals literal index =
        index = length
        || lowercase_word_unit (Text.get line (start + index))
           = Char.code literal.[index]
           && equals literal (index + 1)
      in
      let rec find = function
        | [] -> false
        | literal :: rest ->
            (String.length literal = length && equals literal 0) || find rest
      in
      find buckets.(bucket)

let specials =
  compile_words
    ("$! $$ $& $? $+ $abook $abs $active $activecid "
   ^ "$activewid $address $addtok $agent $agentname $agentstat $agentver "
   ^ "$alias $and $anick $ansi2mirc $aop $appactive $appstate $asc $asctime "
   ^ "$asin $atan $avoice $away $awaymsg $awaytime $banmask $base $bfind "
   ^ "$binoff $biton $bnick $bvar $bytes $calc $cb $cd $ceil $chan $chanmodes "
   ^ "$chantypes $chat $chr $cid $clevel $click $cmdbox $cmdline $cnick $color "
   ^ "$com $comcall $comchan $comerr $compact $compress $comval $cos $count "
   ^ "$cr $crc $creq $crlf $ctime $ctimer $ctrlenter $date $day $daylight "
   ^ "$dbuh $dbuw $dccignore $dccport $dde $ddename $debug $decode $decompress "
   ^ "$deltok $devent $dialog $did $didreg $didtok $didwm $disk $dlevel $dll "
   ^ "$dllcall $dname $dns $duration $ebeeps $editbox $emailaddr $encode \
      $error "
   ^ "$eval $event $exist $feof $ferr $fgetc $file $filename $filtered \
      $finddir "
   ^ "$finddirn $findfile $findfilen $findtok $fline $floor $fopen $fread \
      $fserve "
   ^ "$fulladdress $fulldate $fullname $fullscreen $get $getdir $getdot \
      $gettok $gmt "
   ^ "$group $halted $hash $height $hfind $hget $highlight $hnick $hotline "
   ^ "$hotlinepos $ial $ialchan $ibl $idle $iel $ifmatch $ignore $iif $iil "
   ^ "$inelipse $ini $inmidi $inpaste $inpoly $input $inrect $inroundrect "
   ^ "$insong $instok $int $inwave $ip $isalias $isbit $isdde $isdir $isfile "
   ^ "$isid $islower $istok $isupper $keychar $keyrpt $keyval $knick $lactive "
   ^ "$lactivecid $lactivewid $left $len $level $lf $line $lines $link $lock "
   ^ "$lock $locked $log $logstamp $logstampfmt $longfn $longip $lower $ltimer "
   ^ "$maddress $mask $matchkey $matchtok $md5 $me $menu $menubar $menucontext "
   ^ "$menutype $mid $middir $mircdir $mircexe $mircini $mklogfn $mnick $mode "
   ^ "$modefirst $modelast $modespl $mouse $msfile $network $newnick $nick \
      $nofile "
   ^ "$nopath $noqt $not $notags $notify $null $numeric $numok $oline $onpoly "
   ^ "$opnick $or $ord $os $passivedcc $pic $play $pnick $port $portable \
      $portfree "
   ^ "$pos $prefix $prop $protect $puttok $qt $query $rand $r $rawmsg $read \
      $readomo "
   ^ "$readn $regex $regml $regsub $regsubex $remove $remtok $replace \
      $replacex "
   ^ "$reptok $result $rgb $right $round $scid $scon $script $scriptdir \
      $scriptline "
   ^ "$sdir $send $server $serverip $sfile $sha1 $shortfn $show $signal $sin "
   ^ "$site $sline $snick $snicks $snotify $sock $sockbr $sockerr $sockname "
   ^ "$sorttok $sound $sqrt $ssl $sreq $sslready $status $strip $str $stripped "
   ^ "$syle $submenu $switchbar $tan $target $ticks $time $timer $timestamp "
   ^ "$timestampfmt $timezone $tip $titlebar $toolbar $treebar $trust $ulevel "
   ^ "$ulist $upper $uptime $url $usermode $v1 $v2 $var $vcmd $vcmdstat \
      $vcmdver "
   ^ "$version $vnick $vol $wid $width $wildsite $wildtok $window $wrap $xor")

let commands =
  compile_words
    ("abook ajinvite alias aline ame amsg anick aop auser autojoin avoice "
   ^ "away background ban bcopy beep bread break breplace bset btrunc bunset \
      bwrite "
   ^ "channel clear clearall cline clipboard close cnick color comclose \
      comopen "
   ^ "comreg continue copy creq ctcpreply ctcps dcc dccserver dde ddeserver "
   ^ "debug dec describe dialog did didtok disable disconnect dlevel dline dll "
   ^ "dns dqwindow drawcopy drawdot drawfill drawline drawpic drawrect \
      drawreplace "
   ^ "drawrot drawsave drawscroll drawtext ebeeps echo editbox emailaddr \
      enable "
   ^ "events exit fclose filter findtext finger firewall flash flist flood \
      flush "
   ^ "flushini font fopen fseek fsend fserve fullname fwrite ghide gload gmove "
   ^ "gopts goto gplay gpoint gqreq groups gshow gsize gstop gtalk gunload \
      hadd "
   ^ "halt haltdef hdec hdel help hfree hinc hload hmake hop hsave ial \
      ialclear "
   ^ "ialmark identd if ignore iline inc invite iuser join kick linesep links \
      list "
   ^ "load loadbuf localinfo log mdi me menubar mkdir mnick mode msg nick noop \
      notice "
   ^ "notify omsg onotice part partall pdcc perform play playctrl pop protect \
      pvoice "
   ^ "qme qmsg query queryn quit raw reload remini remote remove rename renwin "
   ^ "reseterror resetidle return rlevel rline rmdir run ruser save savebuf \
      saveini "
   ^ "say scid scon server set showmirc signam sline sockaccept sockclose \
      socklist "
   ^ "socklisten sockmark sockopen sockpause sockread sockrename sockudp \
      sockwrite "
   ^ "sound speak splay sreq strip switchbar timer timestamp titlebar tnick \
      tokenize "
   ^ "toolbar topic tray treebar ulist unload unset unsetall updatenl url uwho "
   ^ "var vcadd vcmd vcrem vol while whois window winhelp write writeint if \
      isalnum "
   ^ "isalpha isaop isavoice isban ischan ishop isignore isin isincs isletter \
      islower "
   ^ "isnotify isnum ison isop isprotect isreg isupper isvoice iswm iswmcs "
   ^ "elseif else goto menu nicklist status title icon size option text edit "
   ^ "button check radio box scroll list combo link tab item")

let parameter_keywords =
  compile_words "if elseif else and not or eq ne in ni for foreach while switch"

let comment stream state =
  let line = Stream.string stream in
  let rec scan index star =
    match at line index with
    | -1 -> Stream.skip_to_end stream
    | 47 when star ->
        Stream.set_pos stream (index + 1);
        state.phase <- Base
    | unit -> scan (index + 1) (unit = 42)
  in
  scan (Stream.pos stream) false;
  Some "comment"

let unparsed stream state =
  let line = Stream.string stream in
  let rec scan index parens =
    match at line index with
    | -1 -> Stream.skip_to_end stream
    | 59 when parens = 2 ->
        Stream.set_pos stream (index + 1);
        state.phase <- Base
    | 41 -> scan (index + 1) (min 3 (parens + 1))
    | 32 -> scan (index + 1) parens
    | _ -> scan (index + 1) 0
  in
  scan (Stream.pos stream) 0;
  Some "meta"

let scan_unparsed_start line start =
  let space unit = unit = 32 in
  let first = skip_while line start space in
  if at line first <> 40 then start
  else
    let second = skip_while line (first + 1) space in
    if at line second = 40 then second + 1 else start

let base stream state =
  let before_params = state.before_params in
  state.before_params <- false;
  let line = Stream.string stream in
  let index = Stream.pos stream in
  let unit = at line index in
  let next = if unit < 0 then index else index + 1 in
  Stream.set_pos stream next;
  let consume start keep = Stream.set_pos stream (skip_while line start keep) in
  let classify_word () =
    consume next base_word_unit;
    let start = Stream.start stream in
    let stop = Stream.pos stream in
    if commands line start stop then Some "keyword"
    else if parameter_keywords line start stop then (
      state.before_params <- true;
      Some "keyword")
    else None
  in
  match unit with
  | 40 ->
      if before_params then state.in_params <- true;
      None
  | 41 ->
      state.in_params <- false;
      None
  | 44 | 46 | 91 | 93 | 123 | 125 -> None
  | unit when digit unit ->
      consume next number_unit;
      Some "number"
  | 92 ->
      let next = if at line next = 92 then next + 1 else next in
      Stream.set_pos stream (if dot_unit (at line next) then next + 1 else next);
      Some "number"
  | 47 when at line next = 42 ->
      Stream.set_pos stream (next + 1);
      state.phase <- Comment;
      comment stream state
  | 59 ->
      let body = scan_unparsed_start line next in
      if body <> next then (
        Stream.set_pos stream body;
        state.phase <- Unparsed;
        unparsed stream state)
      else if state.in_params then classify_word ()
      else (
        Stream.skip_to_end stream;
        Some "comment")
  | 34 ->
      if at line next = 34 then Stream.set_pos stream (next + 1);
      Some "keyword"
  | 36 ->
      consume next identifier_unit;
      if specials line (Stream.start stream) (Stream.pos stream) then
        Some "keyword"
      else (
        state.before_params <- true;
        Some "builtin")
  | 37 ->
      consume next variable_unit;
      state.before_params <- true;
      Some "string"
  | unit when operator unit ->
      consume next operator;
      Some "operator"
  | _ -> classify_word ()

let token stream state =
  if Stream.eat_space stream then None
  else
    match state.phase with
    | Base -> base stream state
    | Comment -> comment stream state
    | Unparsed -> unparsed stream state

let mirc = Mode.Parser.create ~name:"mirc" ~start_state ~copy_state token
