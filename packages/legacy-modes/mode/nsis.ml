(* Ported from CodeMirror Legacy Modes 6.5.5, mode/nsis.js,
   at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

open Simple_mode

type state = Simple_mode.state

(* Leading carets refer to the cursor, and the dropped leading word
   boundaries are followed by required ASCII word characters. *)
let re ?flags source = regexp ?flags ~suffix_independent:true source

let start =
  [
    rule
      ~regexp:
        (re {|(?:[+-]?)(?:0x[\d,a-f]+)|(?:0o[0-7]+)|(?:0b[0,1]+)|(?:\d+.?\d*)|})
      ~token:(Style "number") ();
    rule ~regexp:(re {|"(?:[^\\"]|\\.)*"?|}) ~token:(Style "string") ();
    rule ~regexp:(re {|'(?:[^\\']|\\.)*'?|}) ~token:(Style "string") ();
    rule ~regexp:(re {|`(?:[^\\`]|\\.)*`?|}) ~token:(Style "string") ();
    (* This compile-time rule wins over the later indent rules for
       !macro and !macroend, as in the pinned implementation. *)
    rule
      ~regexp:
        (re ~flags:"i"
           (String.concat ""
              [
                {|\s*(?:\!(addincludedir|addplugindir|appendfile|appendmemfile|assert|cd|define|delfile|echo|error|execute|finalize||};
                {|getdllversion|gettlbversion|include|insertmacro|macro|macroend|macroundef|makensis|packhdr|pragma|searchparse||};
                {|searchreplace|system|tempfile|undef|uninstfinalize|verbose|warning))\b|};
              ]))
      ~token:(Style "keyword") ();
    rule
      ~regexp:(re ~flags:"i" {|\s*(?:\!(if(?:n?def)?|ifmacron?def|macro))\b|})
      ~token:(Style "keyword") ~indent:true ();
    rule
      ~regexp:(re ~flags:"i" {|\s*(?:\!(else|endif|macroend))\b|})
      ~token:(Style "keyword") ~dedent:true ();
    rule
      ~regexp:
        (re ~flags:"i"
           (String.concat ""
              [
                {|\s*(?:Abort|AddBrandingImage|AddSize|AllowRootDirInstall|AllowSkipFiles|AutoCloseWindow|BGFont|BGGradient|BrandingText||};
                {|BringToFront|Call|CallInstDLL|Caption|ChangeUI|CheckBitmap|ClearErrors|CompletedText|ComponentText|CopyFiles|CRCCheck||};
                {|CreateDirectory|CreateFont|CreateShortCut|Delete|DeleteINISec|DeleteINIStr|DeleteRegKey|DeleteRegValue|DetailPrint||};
                {|DetailsButtonText|DirText|DirVar|DirVerify|EnableWindow|EnumRegKey|EnumRegValue|Exch|Exec|ExecShell|ExecShellWait||};
                {|ExecWait|ExpandEnvStrings|File|FileBufSize|FileClose|FileErrorText|FileOpen|FileRead|FileReadByte|FileReadUTF16LE||};
                {|FileReadWord|FileWriteUTF16LE|FileSeek|FileWrite|FileWriteByte|FileWriteWord|FindClose|FindFirst|FindNext|FindWindow||};
                {|FlushINI|GetCurInstType|GetCurrentAddress|GetDlgItem|GetDLLVersion|GetDLLVersionLocal|GetErrorLevel|GetFileTime||};
                {|GetFileTimeLocal|GetFullPathName|GetFunctionAddress|GetInstDirError|GetKnownFolderPath|GetLabelAddress|GetRegView||};
                {|GetShellVarContext|GetTempFileName|GetWinVer|Goto|HideWindow|Icon|IfAbort|IfAltRegView|IfErrors|IfFileExists||};
                {|IfRebootFlag|IfRtlLanguage|IfShellVarContextAll|IfSilent|InitPluginsDir|InstallButtonText|InstallColors|InstallDir||};
                {|InstallDirRegKey|InstProgressFlags|InstType|InstTypeGetText|InstTypeSetText|Int64Cmp|Int64CmpU|Int64Fmt|IntCmp|IntCmpU||};
                {|IntFmt|IntOp|IntPtrCmp|IntPtrCmpU|IntPtrOp|IsWindow|LangString|LicenseBkColor|LicenseData|LicenseForceSelection||};
                {|LicenseLangString|LicenseText|LoadAndSetImage|LoadLanguageFile|LockWindow|LogSet|LogText|ManifestAppendCustomString||};
                {|ManifestDisableWindowFiltering|ManifestDPIAware|ManifestDPIAwareness|ManifestGdiScaling|ManifestLongPathAware||};
                {|ManifestMaxVersionTested|ManifestSupportedOS|MessageBox|MiscButtonText|Name|Nop|OutFile|Page|PageCallbacks|PEAddResource||};
                {|PEDllCharacteristics|PERemoveResource|PESubsysVer|Pop|Push|Quit|ReadEnvStr|ReadINIStr|ReadMemory|ReadRegDWORD|ReadRegStr||};
                {|Reboot|RegDLL|Rename|RequestExecutionLevel|ReserveFile|Return|RMDir|SearchPath|SectionGetFlags|SectionGetInstTypes||};
                {|SectionGetSize|SectionGetText|SectionIn|SectionInstType|SectionSetFlags|SectionSetInstTypes|SectionSetSize||};
                {|SectionSetText|SendMessage|SetAutoClose|SetBrandingImage|SetCompress|SetCompressionLevel|SetCompressor||};
                {|SetCompressorDictSize|SetCtlColors|SetCurInstType|SetDatablockOptimize|SetDateSave|SetDetailsPrint|SetDetailsView||};
                {|SetErrorLevel|SetErrors|SetFileAttributes|SetFont|SetOutPath|SetOverwrite|SetRebootFlag|SetRegView|SetShellVarContext||};
                {|SetSilent|ShowInstDetails|ShowUninstDetails|ShowWindow|SilentInstall|SilentUnInstall|Sleep|SpaceTexts|StrCmp|StrCmpS||};
                {|StrCpy|StrLen|SubCaption|Target|Unicode|UnsafeStrCpy|UninstallButtonText|UninstallCaption|UninstallIcon||};
                {|UninstallSubCaption|UninstallText|UninstPage|UnRegDLL|Var|VIAddVersionKey|VIFileVersion|VIProductVersion|WindowIcon||};
                {|WriteINIStr|WriteRegBin|WriteRegDWORD|WriteRegExpandStr|WriteRegMultiStr|WriteRegNone|WriteRegStr|WriteUninstaller||};
                {|XPStyle)\b|};
              ]))
      ~token:(Style "keyword") ();
    rule
      ~regexp:(re ~flags:"i" {|\s*(?:Function|PageEx|Section(?:Group)?)\b|})
      ~token:(Style "keyword") ~indent:true ();
    rule
      ~regexp:
        (re ~flags:"i" {|\s*(?:(Function|PageEx|Section(?:Group)?)End)\b|})
      ~token:(Style "keyword") ~dedent:true ();
    rule
      ~regexp:
        (re ~flags:"i"
           (String.concat ""
              [
                {|(?:ARCHIVE|FILE_ATTRIBUTE_ARCHIVE|FILE_ATTRIBUTE_HIDDEN|FILE_ATTRIBUTE_NORMAL|FILE_ATTRIBUTE_OFFLINE||};
                {|FILE_ATTRIBUTE_READONLY|FILE_ATTRIBUTE_SYSTEM|FILE_ATTRIBUTE_TEMPORARY|HIDDEN|HKCC|HKCR(32|64)?|HKCU(32|64)?|HKDD||};
                {|HKEY_CLASSES_ROOT|HKEY_CURRENT_CONFIG|HKEY_CURRENT_USER|HKEY_DYN_DATA|HKEY_LOCAL_MACHINE|HKEY_PERFORMANCE_DATA||};
                {|HKEY_USERS|HKLM(32|64)?|HKPD|HKU|IDABORT|IDCANCEL|IDD_DIR|IDD_INST|IDD_INSTFILES|IDD_LICENSE|IDD_SELCOM|IDD_UNINST||};
                {|IDD_VERIFY|IDIGNORE|IDNO|IDOK|IDRETRY|IDYES|MB_ABORTRETRYIGNORE|MB_DEFBUTTON1|MB_DEFBUTTON2|MB_DEFBUTTON3|MB_DEFBUTTON4||};
                {|MB_ICONEXCLAMATION|MB_ICONINFORMATION|MB_ICONQUESTION|MB_ICONSTOP|MB_OK|MB_OKCANCEL|MB_RETRYCANCEL|MB_RIGHT||};
                {|MB_RTLREADING|MB_SETFOREGROUND|MB_TOPMOST|MB_USERICON|MB_YESNO|MB_YESNOCANCEL|NORMAL|OFFLINE|READONLY|SHCTX||};
                {|SHELL_CONTEXT|SW_HIDE|SW_SHOW|SW_SHOWDEFAULT|SW_SHOWMAXIMIZED|SW_SHOWMINIMIZED|SW_SHOWNORMAL|SYSTEM|TEMPORARY)\b|};
              ]))
      ~token:(Style "atom") ();
    rule
      ~regexp:
        (re ~flags:"i"
           (String.concat ""
              [
                {|(?:admin|all|amd64-unicode|auto|both|bottom|bzip2|components|current|custom|default|directory|false|force|hide|highest||};
                {|ifdiff|ifnewer|instfiles|lastused|leave|left|license|listonly|lzma|nevershow|none|normal|notset|off|on|right|show|silent||};
                {|silentlog|textonly|top|true|try|un\.components|un\.custom|un\.directory|un\.instfiles|un\.license|uninstConfirm|user||};
                {|Win10|Win7|Win8|Win8\.1|WinVista|x86-(ansi|unicode)|zlib)\b|};
              ]))
      ~token:(Style "builtin") ();
    (* LogicLib.nsh *)
    rule
      ~regexp:
        (re ~flags:"i"
           (String.concat ""
              [
                {|\$\{(?:And(?:If(?:Not)?|Unless)|Break|Case(?:2|3|4|5|Else)?|Continue|Default|Do(?:Until|While)?|Else(?:If(?:Not)?||};
                {|Unless)?|End(?:If|Select|Switch)|Exit(?:Do|For|While)|For(?:Each)?|If(?:Cmd|Not(?:Then)?|Then)?|Loop(?:Until|While)?||};
                {|Or(?:If(?:Not)?|Unless)|Select|Switch|Unless|While)\}|};
              ]))
      ~token:(Style "variable-2") ~indent:true ();
    (* FileFunc.nsh *)
    rule
      ~regexp:
        (re ~flags:"i"
           (String.concat ""
              [
                {|\$\{(?:BannerTrimPath|DirState|DriveSpace|Get(BaseName|Drives|ExeName|ExePath|FileAttributes|FileExt|FileName||};
                {|FileVersion|Options|OptionsS|Parameters|Parent|Root|Size|Time)|Locate|RefreshShellIcons)\}|};
              ]))
      ~token:(Style "variable-2") ~dedent:true ();
    (* Memento.nsh *)
    rule
      ~regexp:
        (re ~flags:"i"
           {|\$\{(?:Memento(?:Section(?:Done|End|Restore|Save)?|UnselectedSection))\}|})
      ~token:(Style "variable-2") ~dedent:true ();
    (* TextFunc.nsh *)
    rule
      ~regexp:
        (re ~flags:"i"
           {|\$\{(?:Config(?:Read|ReadS|Write|WriteS)|File(?:Join|ReadFromEnd|Recode)|Line(?:Find|Read|Sum)|Text(?:Compare|CompareS)|TrimNewLines)\}|})
      ~token:(Style "variable-2") ~dedent:true ();
    (* WinVer.nsh *)
    rule
      ~regexp:
        (re ~flags:"i"
           {|\$\{(?:(?:At(?:Least|Most)|Is)(?:ServicePack|Win(?:7|8|8\.1|10|11|95|98|200(?:0|3|8(?:R2)?)|ME|NT4|Vista|XP))|Is(?:NT|Server))\}|})
      ~token:(Style "variable") ~dedent:true ();
    (* WordFunc.nsh *)
    rule
      ~regexp:
        (re ~flags:"i"
           {|\$\{(?:StrFilterS?|Version(?:Compare|Convert)|Word(?:AddS?|Find(?:(?:2|3)X)?S?|InsertS?|ReplaceS?))\}|})
      ~token:(Style "keyword") ~dedent:true ();
    (* x64.nsh *)
    rule
      ~regexp:(re ~flags:"i" {|\$\{(?:RunningX64)\}|})
      ~token:(Style "variable") ~dedent:true ();
    rule
      ~regexp:(re ~flags:"i" {|\$\{(?:Disable|Enable)X64FSRedirection\}|})
      ~token:(Style "keyword") ~dedent:true ();
    rule ~regexp:(re {|(#|;).*|}) ~token:(Style "comment") ();
    rule ~regexp:(re {|\/\*|}) ~token:(Style "comment")
      ~transition:(Next "comment") ();
    rule ~regexp:(re {|[-+\/*=<>!]+|}) ~token:(Style "operator") ();
    rule ~regexp:(re {|\$\w[\w\.]*|}) ~token:(Style "variable") ();
    rule ~regexp:(re {|\${[\!\w\.:-]+}|}) ~token:(Style "variableName.constant")
      ();
    rule ~regexp:(re {|\$\([\!\w\.:-]+\)|}) ~token:(Style "atom") ();
  ]

let comment =
  [
    rule ~regexp:(re {|.*?\*\/|}) ~token:(Style "comment")
      ~transition:(Next "start") ();
    rule ~regexp:(re {|.*|}) ~token:(Style "comment") ();
  ]

let nsis =
  simple_mode_exn ~name:"nsis"
    ~language_data:
      (Mode.data ~line:"#" ~block:("/*", "*/")
         ~indent_on_input:
           (Mode.test
              (Mode.regexp ~flags:"i"
                 {|^\s*((Function|PageEx|Section|Section(Group)?)End|(\!(endif|macroend))|\$\{(End(If|Unless|While)|Loop(Until)|Next)\})$|}))
         [])
    ~start
    [ ("comment", comment) ]
