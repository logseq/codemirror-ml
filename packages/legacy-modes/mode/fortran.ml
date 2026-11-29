(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type quote = Single | Double
type state = { mutable quote : quote option }

let words = Hashtbl.create 400
let longest_word = ref 0

let add_words style groups =
  List.iter
    (fun group ->
      String.split_on_char ' ' group
      |> List.iter (fun name ->
          longest_word := max !longest_word (String.length name);
          Hashtbl.replace words name style))
    groups

let () =
  add_words "builtin"
    [
      "abort abs access achar acos adjustl adjustr aimag aint alarm all";
      "allocated alog amax amin amod and anint any asin associated atan besj";
      "besjn besy besyn bit_size btest cabs ccos ceiling cexp char chdir chmod";
      "clog cmplx command_argument_count complex conjg cos cosh count cpu_time";
      "cshift csin csqrt ctime c_funloc c_loc c_associated c_null_ptr";
      "c_null_funptr c_f_pointer c_null_char c_alert c_backspace c_form_feed";
      "c_new_line c_carriage_return c_horizontal_tab c_vertical_tab dabs dacos";
      "dasin datan date_and_time dbesj dbesjn dbesy dbesyn dble dcos dcosh";
      "ddim derf derfc dexp digits dim dint dlog dmax dmin dmod dnint";
      "dot_product dprod dsign dsinh dsin dsqrt dtanh dtan dtime eoshift";
      "epsilon erf erfc etime exit exp exponent extends_type_of fdate fget";
      "fgetc float floor flush fnum fputc fput fraction fseek fstat ftell";
      "gerror getarg get_command get_command_argument get_environment_variable";
      "getcwd getenv getgid getlog getpid getuid gmtime hostnm huge iabs";
      "iachar iand iargc ibclr ibits ibset ichar idate idim idint idnint ieor";
      "ierrno ifix imag imagpart index int ior irand isatty ishft ishftc isign";
      "iso_c_binding is_iostat_end is_iostat_eor itime kill kind lbound len";
      "len_trim lge lgt link lle llt lnblnk loc log logical long lshift lstat";
      "ltime matmul max maxexponent maxloc maxval mclock merge move_alloc min";
      "minexponent minloc minval mod modulo mvbits nearest new_line nint not";
      "or pack perror precision present product radix rand random_number";
      "random_seed range real realpart rename repeat reshape rrspacing rshift";
      "same_type_as scale scan second selected_int_kind selected_real_kind";
      "set_exponent shape short sign signal sinh sin sleep sngl spacing spread";
      "sqrt srand stat sum symlnk system system_clock tan tanh time tiny";
      "transfer transpose trim ttynam ubound umask unlink unpack verify xor";
      "zabs zcos zexp zlog zsin zsqrt c_bool c_char c_double c_double_complex";
      "c_float c_float_complex c_funptr c_int c_int16_t c_int32_t c_int64_t";
      "c_int8_t c_int_fast16_t c_int_fast32_t c_int_fast64_t c_int_fast8_t";
      "c_int_least16_t c_int_least32_t c_int_least64_t c_int_least8_t";
      "c_intmax_t c_intptr_t c_long c_long_double c_long_double_complex";
      "c_long_long c_ptr c_short c_signed_char c_size_t character double";
      "integer";
    ];
  add_words "keyword"
    [
      "abstract accept allocatable allocate array assign asynchronous";
      "backspace bind block byte call case class close common contains";
      "continue cycle data deallocate decode deferred dimension do elemental";
      "else encode end endif entry enumerator equivalence exit external";
      "extrinsic final forall format function generic go goto if implicit";
      "import include inquire intent interface intrinsic module namelist";
      "non_intrinsic non_overridable none nopass nullify open optional options";
      "parameter pass pause pointer print private program protected public";
      "pure read recursive result return rewind save select sequence stop";
      "subroutine target then to type use value volatile where while write";
    ]

let at line i = if i >= 0 && i < Text.length line then Text.get line i else -1
let digit code = code >= 48 && code <= 57
let uppercase code = code >= 65 && code <= 90
let lowercase code = code >= 97 && code <= 122
let word code = uppercase code || lowercase code || digit code || code = 95
let lower_ascii code = if uppercase code then code + 32 else code

let operator = function
  | 43 | 45 | 42 | 38 | 61 | 60 | 62 | 47 | 58 -> true
  | _ -> false

let rec take line predicate i =
  if predicate (at line i) then take line predicate (i + 1) else i

let literal_operators =
  [
    ".and.";
    ".or.";
    ".eq.";
    ".lt.";
    ".le.";
    ".gt.";
    ".ge.";
    ".ne.";
    ".not.";
    ".eqv.";
    ".neqv.";
  ]

let dot_operator line start =
  let matches name =
    let rec equal i =
      i = String.length name
      || lower_ascii (at line (start + i)) = Char.code name.[i]
         && equal (i + 1)
    in
    equal 1
  in
  Option.map String.length (List.find_opt matches literal_operators)

let name_style stream =
  (* The tables contain ASCII words. Only the Kelvin sign lowercases to an
     ASCII letter outside that range, and [\w] allows it only as the initial
     token code unit because the first unit was consumed unconditionally. *)
  let name = Stream.current stream in
  let length = Text.length name in
  if length = 0 || length > !longest_word then "variable"
  else
    let lowercase = Bytes.create length in
    let rec lookup i =
      if i = length then
        Option.value
          (Hashtbl.find_opt words (Bytes.to_string lowercase))
          ~default:"variable"
      else
        let code = Text.get name i in
        let code = if code = 0x212a then 107 else lower_ascii code in
        if code > 127 then "variable"
        else (
          Bytes.set lowercase i (Char.chr code);
          lookup (i + 1))
    in
    lookup 0

let finish stream stop style =
  Stream.set_pos stream stop;
  Some style

let string stream state line start quote =
  let delimiter = match quote with Single -> 39 | Double -> 34 in
  let rec scan i escaped =
    match at line i with
    | -1 ->
        if not escaped then state.quote <- None;
        i
    | code when (not escaped) && code = delimiter ->
        state.quote <- None;
        i + 1
    | code -> scan (i + 1) ((not escaped) && code = 92)
  in
  finish stream (scan start false) "string"

let base stream state line start =
  let first = at line start in
  match if first = 46 then dot_operator line start else None with
  | Some length -> finish stream (start + length) "operator"
  | None -> (
      let next = start + 1 in
      match first with
      | -1 -> Some "variable"
      | 33 -> finish stream (Text.length line) "comment"
      | 34 | 39 ->
          let quote = if first = 39 then Single else Double in
          state.quote <- Some quote;
          string stream state line next quote
      | 40 | 41 | 44 | 91 | 93 ->
          Stream.set_pos stream next;
          None
      | code when digit code ->
          finish stream
            (take line (fun code -> word code || code = 46) next)
            "number"
      | code when operator code ->
          finish stream (take line operator next) "operator"
      | _ ->
          Stream.set_pos stream
            (take line (fun code -> word code || code = 36) next);
          Some (name_style stream))

let token stream state =
  if Stream.eat_space stream then None
  else
    let line = Stream.string stream and start = Stream.pos stream in
    match state.quote with
    | None -> base stream state line start
    | Some quote -> string stream state line start quote

let fortran =
  Mode.Parser.create ~name:"fortran"
    ~start_state:(fun _ -> { quote = None })
    ~copy_state:(fun state -> { quote = state.quote })
    token
