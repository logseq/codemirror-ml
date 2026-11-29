(* Ported from @codemirror/legacy-modes at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text
module Regexp = Codemirror_regexp

let keyword_pattern =
  String.concat "|"
    [
      {|begin|break|catch|continue|data|default|do|dynamicparam|};
      {|else|elseif|end|exit|filter|finally|for|foreach|from|function|if|in|};
      {|param|process|return|switch|throw|trap|try|until|where|while|};
    ]

let word_operator_pattern =
  String.concat "|"
    [
      {|f|};
      {|b?not|};
      {|[ic]?split|};
      {|join|};
      {|is(?:not)?|};
      {|as|};
      {|[ic]?(?:eq|ne|[gl][te])|};
      {|[ic]?(?:not)?(?:like|match|contains)|};
      {|[ic]?replace|};
      {|b?(?:and|or|xor)|};
    ]

let named_builtin_pattern =
  String.concat "|"
    [
      {|Add-(?:Computer|Content|History|Member|PSSnapin|Type)|};
      {|Checkpoint-Computer|};
      {|Clear-(?:Content|EventLog|History|Host|Item(?:Property)?|Variable)|};
      {|Compare-Object|};
      {|Complete-Transaction|};
      {|Connect-PSSession|};
      {|ConvertFrom-(?:Csv|Json|SecureString|StringData)|};
      {|Convert-Path|};
      {|ConvertTo-(?:Csv|Html|Json|SecureString|Xml)|};
      {|Copy-Item(?:Property)?|};
      {|Debug-Process|};
      {|Disable-(?:ComputerRestore|PSBreakpoint|PSRemoting|PSSessionConfiguration)|};
      {|Disconnect-PSSession|};
      {|Enable-(?:ComputerRestore|PSBreakpoint|PSRemoting|PSSessionConfiguration)|};
      {|(?:Enter|Exit)-PSSession|};
      {|Export-(?:Alias|Clixml|Console|Counter|Csv|FormatData|ModuleMember|PSSession)|};
      {|ForEach-Object|};
      {|Format-(?:Custom|List|Table|Wide)|};
      {|Get-(?:Acl|Alias|AuthenticodeSignature|ChildItem|Command|ComputerRestorePoint|Content|ControlPanelItem|Counter||}
      ^ {|Credential|Culture|Date|Event|EventLog|EventSubscriber|ExecutionPolicy|FormatData|Help|History|Host|HotFix||}
      ^ {|Item|ItemProperty|Job|Location|Member|Module|PfxCertificate|Process|PSBreakpoint|PSCallStack|PSDrive||}
      ^ {|PSProvider|PSSession|PSSessionConfiguration|PSSnapin|Random|Service|TraceSource|Transaction|TypeData|UICulture||}
      ^ {|Unique|Variable|Verb|WinEvent|WmiObject)|};
      {|Group-Object|};
      {|Import-(?:Alias|Clixml|Counter|Csv|LocalizedData|Module|PSSession)|};
      {|ImportSystemModules|};
      {|Invoke-(?:Command|Expression|History|Item|RestMethod|WebRequest|WmiMethod)|};
      {|Join-Path|};
      {|Limit-EventLog|};
      {|Measure-(?:Command|Object)|};
      {|Move-Item(?:Property)?|};
      {|New-(?:Alias|Event|EventLog|Item(?:Property)?|Module|ModuleManifest|Object|PSDrive|PSSession||}
      ^ {|PSSessionConfigurationFile|PSSessionOption|PSTransportOption|Service|TimeSpan|Variable|WebServiceProxy||}
      ^ {|WinEvent)|};
      {|Out-(?:Default|File|GridView|Host|Null|Printer|String)|};
      {|Pause|};
      {|(?:Pop|Push)-Location|};
      {|Read-Host|};
      {|Receive-(?:Job|PSSession)|};
      {|Register-(?:EngineEvent|ObjectEvent|PSSessionConfiguration|WmiEvent)|};
      {|Remove-(?:Computer|Event|EventLog|Item(?:Property)?|Job|Module|PSBreakpoint|PSDrive|PSSession|PSSnapin||}
      ^ {|TypeData|Variable|WmiObject)|};
      {|Rename-(?:Computer|Item(?:Property)?)|};
      {|Reset-ComputerMachinePassword|};
      {|Resolve-Path|};
      {|Restart-(?:Computer|Service)|};
      {|Restore-Computer|};
      {|Resume-(?:Job|Service)|};
      {|Save-Help|};
      {|Select-(?:Object|String|Xml)|};
      {|Send-MailMessage|};
      {|Set-(?:Acl|Alias|AuthenticodeSignature|Content|Date|ExecutionPolicy|Item(?:Property)?|Location|PSBreakpoint||}
      ^ {|PSDebug|PSSessionConfiguration|Service|StrictMode|TraceSource|Variable|WmiInstance)|};
      {|Show-(?:Command|ControlPanelItem|EventLog)|};
      {|Sort-Object|};
      {|Split-Path|};
      {|Start-(?:Job|Process|Service|Sleep|Transaction|Transcript)|};
      {|Stop-(?:Computer|Job|Process|Service|Transcript)|};
      {|Suspend-(?:Job|Service)|};
      {|TabExpansion2|};
      {|Tee-Object|};
      {|Test-(?:ComputerSecureChannel|Connection|ModuleManifest|Path|PSSessionConfigurationFile)|};
      {|Trace-Command|};
      {|Unblock-File|};
      {|Undo-Transaction|};
      {|Unregister-(?:Event|PSSessionConfiguration)|};
      {|Update-(?:FormatData|Help|List|TypeData)|};
      {|Use-Transaction|};
      {|Wait-(?:Event|Job|Process)|};
      {|Where-Object|};
      {|Write-(?:Debug|Error|EventLog|Host|Output|Progress|Verbose|Warning)|};
      {|cd|help|mkdir|more|oss|prompt|};
      {|ac|asnp|cat|cd|chdir|clc|clear|clhy|cli|clp|cls|clv|cnsn|compare|copy|cp|cpi|cpp|cvpa|dbp|del|diff|dir|dnsn||}
      ^ {|ebp|};
      {|echo|epal|epcsv|epsn|erase|etsn|exsn|fc|fl|foreach|ft|fw|gal|gbp|gc|gci|gcm|gcs|gdr|ghy|gi|gjb|gl|gm|gmo|gp||}
      ^ {|gps|};
      {|group|gsn|gsnp|gsv|gu|gv|gwmi|h|history|icm|iex|ihy|ii|ipal|ipcsv|ipmo|ipsn|irm|ise|iwmi|iwr|kill|lp|ls|man|md|};
      {|measure|mi|mount|move|mp|mv|nal|ndr|ni|nmo|npssc|nsn|nv|ogv|oh|popd|ps|pushd|pwd|r|rbp|rcjb|rcsn|rd|rdr|ren|ri|};
      {|rjb|rm|rmdir|rmo|rni|rnp|rp|rsn|rsnp|rujb|rv|rvpa|rwmi|sajb|sal|saps|sasv|sbp|sc|select|set|shcm|si|sl|sleep||}
      ^ {|sls|};
      {|sort|sp|spjb|spps|spsv|start|sujb|sv|swmi|tee|trcm|type|where|wjb|write|};
    ]

let variable_builtin_pattern =
  String.concat "|"
    [
      {|[$?^_]|Args|ConfirmPreference|ConsoleFileName|DebugPreference|Error|ErrorActionPreference|ErrorView||}
      ^ {|ExecutionContext|};
      {|FormatEnumerationLimit|Home|Host|Input|MaximumAliasCount|MaximumDriveCount|MaximumErrorCount||}
      ^ {|MaximumFunctionCount|};
      {|MaximumHistoryCount|MaximumVariableCount|MyInvocation|NestedPromptLevel|OutputEncoding|Pid|Profile||}
      ^ {|ProgressPreference|};
      {|PSBoundParameters|PSCommandPath|PSCulture|PSDefaultParameterValues|PSEmailServer|PSHome|PSScriptRoot||}
      ^ {|PSSessionApplicationName|};
      {|PSSessionConfigurationName|PSSessionOption|PSUICulture|PSVersionTable|Pwd|ShellId|StackTrace|VerbosePreference|};
      {|WarningPreference|WhatIfPreference|};
      {|Event|EventArgs|EventSubscriber|Sender|};
      {|Matches|Ofs|ForEach|LastExitCode|PSCmdlet|PSItem|PSSenderInfo|This|};
      {|true|false|null|};
    ]

let grammar, grammar_styles =
  let boundary = {|(?=[^A-Za-z\d\-_]|$)|} in
  let rules =
    [
      ("(?:" ^ keyword_pattern ^ ")" ^ boundary, "keyword");
      ( {|(?:0x[\da-f]+|(?:\d+\.\d+|\d\.|\.\d+|\d+)(?:e[+-]?\d+)?)[ld]?(?:[kmgtp]b)?|},
        "number" );
      ( {|-(?:|} ^ word_operator_pattern
        ^ {|)\b|[+\-*\/%]=|\+\+|--|\.\.|[+\-*&^%:=!|\/]|<(?!#)|(?!#)>|},
        "operator" );
      ( {|(?:[A-Z]:|%|\?||} ^ named_builtin_pattern ^ {||\$(?:|}
        ^ variable_builtin_pattern ^ "))" ^ boundary,
        "builtin" );
      ({|[\[\]{},;\x60\\.]|@[({]|}, "punctuation");
      ({|[A-Za-z_][A-Za-z_\d-]*\b|}, "variable");
    ]
  in
  let pattern =
    rules
    |> List.map (fun (pattern, _) -> "(" ^ pattern ^ ")")
    |> String.concat "|"
  in
  (* Sticky matching is equivalent to matching at the start of the suffix.
     These rules need no context before the cursor. *)
  (Mode.regexp ~flags:"iy" pattern, Array.of_list (List.map snd rules))

type quote = Single | Double
type string_context = Quoted | Here

type tokenizer =
  | Base
  | Double_quote
  | Here_string of quote
  | Interpolation of string_context
  | Block_comment
  | Braced_variable

type return_frame =
  | After_variable of string_context
  | After_expression of int * string_context

type state = {
  mutable tokenizer : tokenizer;
  mutable bracket_depth : int;
  mutable returns : return_frame list;
  mutable regexp_line : (Text.t * Regexp.Utf16.t) option;
}

let match_grammar stream state =
  let line = Stream.string stream in
  let input =
    match state.regexp_line with
    | Some (cached, input) when cached == line -> input
    | _ ->
        let input = Regexp.Utf16.of_code_units (Text.to_code_units line) in
        state.regexp_line <- Some (line, input);
        input
  in
  match fst (Regexp.exec ~last_index:(Stream.pos stream) grammar input) with
  | None -> None
  | Some matched ->
      Stream.set_pos stream (Regexp.span matched).stop;
      let rec style index =
        if Option.is_some (Regexp.capture matched (index + 1)) then
          Some grammar_styles.(index)
        else style (index + 1)
      in
      style 0

let peek stream =
  if Stream.eol stream then -1
  else Text.get (Stream.string stream) (Stream.pos stream)

let advance stream = Stream.set_pos stream (Stream.pos stream + 1)

let eat stream code_unit =
  if peek stream = code_unit then (
    advance stream;
    true)
  else false

let variable_code_unit = function
  | 0x2d | 0x3a | 0x5f -> true
  | unit ->
      (unit >= 0x30 && unit <= 0x39)
      || (unit >= 0x41 && unit <= 0x5a)
      || (unit >= 0x61 && unit <= 0x7a)

let string_style = Some "string"
let variable_style = Some "variable"
let comment_style = Some "comment"
let punctuation_style = Some "punctuation"
let error_style = Some "error"
let interpolate_expression = Mode.text "$("
let single_here_end = Mode.text "'@"
let double_here_end = Mode.text "\"@"

let rec token stream state =
  match state.tokenizer with
  | Base -> token_base stream state
  | Double_quote -> token_double_quote stream state
  | Here_string quote -> token_here_string stream state quote
  | Interpolation context -> token_interpolation stream state context
  | Block_comment -> token_comment stream state
  | Braced_variable -> token_braced_variable stream state

and token_base stream state =
  match state.returns with
  | After_variable context :: rest -> resume_string stream state context rest
  | After_expression (depth, context) :: rest when depth = state.bracket_depth
    ->
      resume_string stream state context rest
  | _ -> (
      if Stream.eat_space stream then None
      else if eat stream 0x28 then (
        state.bracket_depth <- state.bracket_depth + 1;
        punctuation_style)
      else if eat stream 0x29 then (
        state.bracket_depth <- state.bracket_depth - 1;
        punctuation_style)
      else
        match match_grammar stream state with
        | Some _ as style -> style
        | None -> token_unmatched stream state)

and resume_string stream state context rest =
  state.returns <- rest;
  state.tokenizer <-
    (match context with Quoted -> Double_quote | Here -> Here_string Double);
  token stream state

and token_unmatched stream state =
  let unit = peek stream in
  if unit <> -1 then advance stream;
  match unit with
  | 0x27 -> token_single_quote stream state
  | 0x24 -> token_variable stream state
  | 0x22 -> token_double_quote stream state
  | 0x3c when eat stream 0x23 ->
      state.tokenizer <- Block_comment;
      token_comment stream state
  | 0x23 ->
      Stream.skip_to_end stream;
      comment_style
  | 0x40 -> token_at_sign stream state
  | _ -> error_style

and token_at_sign stream state =
  let quote =
    if eat stream 0x22 then Some Double
    else if eat stream 0x27 then Some Single
    else None
  in
  if Stream.eol stream then
    match quote with
    | Some quote ->
        state.tokenizer <- Here_string quote;
        token_here_string stream state quote
    | None -> error_style
  else
    match peek stream with
    | 0x28 | 0x7b -> punctuation_style
    | unit when variable_code_unit unit -> token_variable stream state
    | _ -> error_style

and token_single_quote stream state =
  match peek stream with
  | -1 -> error_style
  | 0x27 ->
      advance stream;
      if eat stream 0x27 then token_single_quote stream state
      else (
        state.tokenizer <- Base;
        string_style)
  | _ ->
      advance stream;
      token_single_quote stream state

and token_double_quote stream state =
  match peek stream with
  | -1 -> error_style
  | 0x24 ->
      state.tokenizer <- Interpolation Quoted;
      string_style
  | 0x60 ->
      advance stream;
      if not (Stream.eol stream) then advance stream;
      token_double_quote stream state
  | 0x22 ->
      advance stream;
      if eat stream 0x22 then token_double_quote stream state
      else (
        state.tokenizer <- Base;
        string_style)
  | _ ->
      advance stream;
      token_double_quote stream state

and token_here_string stream state quote =
  let closing =
    match quote with Single -> single_here_end | Double -> double_here_end
  in
  (if Stream.sol stream && Stream.match_string stream closing then
     state.tokenizer <- Base
   else
     match quote with
     | Single -> Stream.skip_to_end stream
     | Double -> scan_double_here stream state);
  string_style

and scan_double_here stream state =
  match peek stream with
  | -1 -> ()
  | 0x24 -> state.tokenizer <- Interpolation Here
  | 0x60 ->
      advance stream;
      if not (Stream.eol stream) then advance stream;
      scan_double_here stream state
  | _ ->
      advance stream;
      scan_double_here stream state

and token_interpolation stream state context =
  if Stream.match_string stream interpolate_expression then (
    state.returns <-
      After_expression (state.bracket_depth, context) :: state.returns;
    state.tokenizer <- Base;
    state.bracket_depth <- state.bracket_depth + 1;
    punctuation_style)
  else (
    if not (Stream.eol stream) then advance stream;
    state.returns <- After_variable context :: state.returns;
    token_variable stream state)

and token_comment stream state =
  let rec scan after_hash =
    match peek stream with
    | -1 -> ()
    | 0x3e when after_hash ->
        advance stream;
        state.tokenizer <- Base
    | unit ->
        advance stream;
        scan (unit = 0x23)
  in
  scan false;
  comment_style

and token_variable stream state =
  if eat stream 0x7b then (
    state.tokenizer <- Braced_variable;
    token_braced_variable stream state)
  else (
    state.tokenizer <- Base;
    let rec scan () =
      if variable_code_unit (peek stream) then (
        advance stream;
        scan ())
    in
    let start = Stream.pos stream in
    scan ();
    if Stream.pos stream = start then error_style else variable_style)

and token_braced_variable stream state =
  match peek stream with
  | -1 -> variable_style
  | 0x7d ->
      advance stream;
      state.tokenizer <- Base;
      variable_style
  | _ ->
      advance stream;
      token_braced_variable stream state

let power_shell =
  let start_state _ =
    { tokenizer = Base; bracket_depth = 0; returns = []; regexp_line = None }
  in
  let copy_state state =
    (* Return frames are immutable, and the prepared regex input is line-local. *)
    { state with regexp_line = None }
  in
  let tokenize stream state =
    let style = token stream state in
    if Stream.eol stream then state.regexp_line <- None;
    style
  in
  Mode.Parser.create ~name:"powershell" ~start_state ~copy_state
    ~language_data:(Mode.data ~line:"#" ~block:("<#", "#>") [])
    tokenize
