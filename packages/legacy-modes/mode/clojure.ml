(* Ported from @codemirror/legacy-modes at cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

let atoms = [ "false"; "nil"; "true" ]

let special_forms =
  [
    ".";
    "catch";
    "def";
    "do";
    "if";
    "monitor-enter";
    "monitor-exit";
    "new";
    "quote";
    "recur";
    "set!";
    "throw";
    "try";
    "var";
  ]

let core_symbols =
  [
    "*";
    "*'";
    "*1";
    "*2";
    "*3";
    "*agent*";
    "*allow-unresolved-vars*";
    "*assert*";
    "*clojure-version*";
    "*command-line-args*";
    "*compile-files*";
    "*compile-path*";
    "*compiler-options*";
    "*data-readers*";
    "*default-data-reader-fn*";
    "*e";
    "*err*";
    "*file*";
    "*flush-on-newline*";
    "*fn-loader*";
    "*in*";
    "*math-context*";
    "*ns*";
    "*out*";
    "*print-dup*";
    "*print-length*";
    "*print-level*";
    "*print-meta*";
    "*print-namespace-maps*";
    "*print-readably*";
    "*read-eval*";
    "*reader-resolver*";
    "*source-path*";
    "*suppress-read*";
    "*unchecked-math*";
    "*use-context-classloader*";
    "*verbose-defrecords*";
    "*warn-on-reflection*";
    "+";
    "+'";
    "-";
    "-'";
    "->";
    "->>";
    "->ArrayChunk";
    "->Eduction";
    "->Vec";
    "->VecNode";
    "->VecSeq";
    "-cache-protocol-fn";
    "-reset-methods";
    "..";
    "/";
    "<";
    "<=";
    "=";
    "==";
    ">";
    ">=";
    "EMPTY-NODE";
    "Inst";
    "StackTraceElement->vec";
    "Throwable->map";
    "accessor";
    "aclone";
    "add-classpath";
    "add-watch";
    "agent";
    "agent-error";
    "agent-errors";
    "aget";
    "alength";
    "alias";
    "all-ns";
    "alter";
    "alter-meta!";
    "alter-var-root";
    "amap";
    "ancestors";
    "and";
    "any?";
    "apply";
    "areduce";
    "array-map";
    "as->";
    "aset";
    "aset-boolean";
    "aset-byte";
    "aset-char";
    "aset-double";
    "aset-float";
    "aset-int";
    "aset-long";
    "aset-short";
    "assert";
    "assoc";
    "assoc!";
    "assoc-in";
    "associative?";
    "atom";
    "await";
    "await-for";
    "await1";
    "bases";
    "bean";
    "bigdec";
    "bigint";
    "biginteger";
    "binding";
    "bit-and";
    "bit-and-not";
    "bit-clear";
    "bit-flip";
    "bit-not";
    "bit-or";
    "bit-set";
    "bit-shift-left";
    "bit-shift-right";
    "bit-test";
    "bit-xor";
    "boolean";
    "boolean-array";
    "boolean?";
    "booleans";
    "bound-fn";
    "bound-fn*";
    "bound?";
    "bounded-count";
    "butlast";
    "byte";
    "byte-array";
    "bytes";
    "bytes?";
    "case";
    "cast";
    "cat";
    "char";
    "char-array";
    "char-escape-string";
    "char-name-string";
    "char?";
    "chars";
    "chunk";
    "chunk-append";
    "chunk-buffer";
    "chunk-cons";
    "chunk-first";
    "chunk-next";
    "chunk-rest";
    "chunked-seq?";
    "class";
    "class?";
    "clear-agent-errors";
    "clojure-version";
    "coll?";
    "comment";
    "commute";
    "comp";
    "comparator";
    "compare";
    "compare-and-set!";
    "compile";
    "complement";
    "completing";
    "concat";
    "cond";
    "cond->";
    "cond->>";
    "condp";
    "conj";
    "conj!";
    "cons";
    "constantly";
    "construct-proxy";
    "contains?";
    "count";
    "counted?";
    "create-ns";
    "create-struct";
    "cycle";
    "dec";
    "dec'";
    "decimal?";
    "declare";
    "dedupe";
    "default-data-readers";
    "definline";
    "definterface";
    "defmacro";
    "defmethod";
    "defmulti";
    "defn";
    "defn-";
    "defonce";
    "defprotocol";
    "defrecord";
    "defstruct";
    "deftype";
    "delay";
    "delay?";
    "deliver";
    "denominator";
    "deref";
    "derive";
    "descendants";
    "destructure";
    "disj";
    "disj!";
    "dissoc";
    "dissoc!";
    "distinct";
    "distinct?";
    "doall";
    "dorun";
    "doseq";
    "dosync";
    "dotimes";
    "doto";
    "double";
    "double-array";
    "double?";
    "doubles";
    "drop";
    "drop-last";
    "drop-while";
    "eduction";
    "empty";
    "empty?";
    "ensure";
    "ensure-reduced";
    "enumeration-seq";
    "error-handler";
    "error-mode";
    "eval";
    "even?";
    "every-pred";
    "every?";
    "ex-data";
    "ex-info";
    "extend";
    "extend-protocol";
    "extend-type";
    "extenders";
    "extends?";
    "false?";
    "ffirst";
    "file-seq";
    "filter";
    "filterv";
    "find";
    "find-keyword";
    "find-ns";
    "find-protocol-impl";
    "find-protocol-method";
    "find-var";
    "first";
    "flatten";
    "float";
    "float-array";
    "float?";
    "floats";
    "flush";
    "fn";
    "fn?";
    "fnext";
    "fnil";
    "for";
    "force";
    "format";
    "frequencies";
    "future";
    "future-call";
    "future-cancel";
    "future-cancelled?";
    "future-done?";
    "future?";
    "gen-class";
    "gen-interface";
    "gensym";
    "get";
    "get-in";
    "get-method";
    "get-proxy-class";
    "get-thread-bindings";
    "get-validator";
    "group-by";
    "halt-when";
    "hash";
    "hash-combine";
    "hash-map";
    "hash-ordered-coll";
    "hash-set";
    "hash-unordered-coll";
    "ident?";
    "identical?";
    "identity";
    "if-let";
    "if-not";
    "if-some";
    "ifn?";
    "import";
    "in-ns";
    "inc";
    "inc'";
    "indexed?";
    "init-proxy";
    "inst-ms";
    "inst-ms*";
    "inst?";
    "instance?";
    "int";
    "int-array";
    "int?";
    "integer?";
    "interleave";
    "intern";
    "interpose";
    "into";
    "into-array";
    "ints";
    "io!";
    "isa?";
    "iterate";
    "iterator-seq";
    "juxt";
    "keep";
    "keep-indexed";
    "key";
    "keys";
    "keyword";
    "keyword?";
    "last";
    "lazy-cat";
    "lazy-seq";
    "let";
    "letfn";
    "line-seq";
    "list";
    "list*";
    "list?";
    "load";
    "load-file";
    "load-reader";
    "load-string";
    "loaded-libs";
    "locking";
    "long";
    "long-array";
    "longs";
    "loop";
    "macroexpand";
    "macroexpand-1";
    "make-array";
    "make-hierarchy";
    "map";
    "map-entry?";
    "map-indexed";
    "map?";
    "mapcat";
    "mapv";
    "max";
    "max-key";
    "memfn";
    "memoize";
    "merge";
    "merge-with";
    "meta";
    "method-sig";
    "methods";
    "min";
    "min-key";
    "mix-collection-hash";
    "mod";
    "munge";
    "name";
    "namespace";
    "namespace-munge";
    "nat-int?";
    "neg-int?";
    "neg?";
    "newline";
    "next";
    "nfirst";
    "nil?";
    "nnext";
    "not";
    "not-any?";
    "not-empty";
    "not-every?";
    "not=";
    "ns";
    "ns-aliases";
    "ns-imports";
    "ns-interns";
    "ns-map";
    "ns-name";
    "ns-publics";
    "ns-refers";
    "ns-resolve";
    "ns-unalias";
    "ns-unmap";
    "nth";
    "nthnext";
    "nthrest";
    "num";
    "number?";
    "numerator";
    "object-array";
    "odd?";
    "or";
    "parents";
    "partial";
    "partition";
    "partition-all";
    "partition-by";
    "pcalls";
    "peek";
    "persistent!";
    "pmap";
    "pop";
    "pop!";
    "pop-thread-bindings";
    "pos-int?";
    "pos?";
    "pr";
    "pr-str";
    "prefer-method";
    "prefers";
    "primitives-classnames";
    "print";
    "print-ctor";
    "print-dup";
    "print-method";
    "print-simple";
    "print-str";
    "printf";
    "println";
    "println-str";
    "prn";
    "prn-str";
    "promise";
    "proxy";
    "proxy-call-with-super";
    "proxy-mappings";
    "proxy-name";
    "proxy-super";
    "push-thread-bindings";
    "pvalues";
    "qualified-ident?";
    "qualified-keyword?";
    "qualified-symbol?";
    "quot";
    "rand";
    "rand-int";
    "rand-nth";
    "random-sample";
    "range";
    "ratio?";
    "rational?";
    "rationalize";
    "re-find";
    "re-groups";
    "re-matcher";
    "re-matches";
    "re-pattern";
    "re-seq";
    "read";
    "read-line";
    "read-string";
    "reader-conditional";
    "reader-conditional?";
    "realized?";
    "record?";
    "reduce";
    "reduce-kv";
    "reduced";
    "reduced?";
    "reductions";
    "ref";
    "ref-history-count";
    "ref-max-history";
    "ref-min-history";
    "ref-set";
    "refer";
    "refer-clojure";
    "reify";
    "release-pending-sends";
    "rem";
    "remove";
    "remove-all-methods";
    "remove-method";
    "remove-ns";
    "remove-watch";
    "repeat";
    "repeatedly";
    "replace";
    "replicate";
    "require";
    "reset!";
    "reset-meta!";
    "reset-vals!";
    "resolve";
    "rest";
    "restart-agent";
    "resultset-seq";
    "reverse";
    "reversible?";
    "rseq";
    "rsubseq";
    "run!";
    "satisfies?";
    "second";
    "select-keys";
    "send";
    "send-off";
    "send-via";
    "seq";
    "seq?";
    "seqable?";
    "seque";
    "sequence";
    "sequential?";
    "set";
    "set-agent-send-executor!";
    "set-agent-send-off-executor!";
    "set-error-handler!";
    "set-error-mode!";
    "set-validator!";
    "set?";
    "short";
    "short-array";
    "shorts";
    "shuffle";
    "shutdown-agents";
    "simple-ident?";
    "simple-keyword?";
    "simple-symbol?";
    "slurp";
    "some";
    "some->";
    "some->>";
    "some-fn";
    "some?";
    "sort";
    "sort-by";
    "sorted-map";
    "sorted-map-by";
    "sorted-set";
    "sorted-set-by";
    "sorted?";
    "special-symbol?";
    "spit";
    "split-at";
    "split-with";
    "str";
    "string?";
    "struct";
    "struct-map";
    "subs";
    "subseq";
    "subvec";
    "supers";
    "swap!";
    "swap-vals!";
    "symbol";
    "symbol?";
    "sync";
    "tagged-literal";
    "tagged-literal?";
    "take";
    "take-last";
    "take-nth";
    "take-while";
    "test";
    "the-ns";
    "thread-bound?";
    "time";
    "to-array";
    "to-array-2d";
    "trampoline";
    "transduce";
    "transient";
    "tree-seq";
    "true?";
    "type";
    "unchecked-add";
    "unchecked-add-int";
    "unchecked-byte";
    "unchecked-char";
    "unchecked-dec";
    "unchecked-dec-int";
    "unchecked-divide-int";
    "unchecked-double";
    "unchecked-float";
    "unchecked-inc";
    "unchecked-inc-int";
    "unchecked-int";
    "unchecked-long";
    "unchecked-multiply";
    "unchecked-multiply-int";
    "unchecked-negate";
    "unchecked-negate-int";
    "unchecked-remainder-int";
    "unchecked-short";
    "unchecked-subtract";
    "unchecked-subtract-int";
    "underive";
    "unquote";
    "unquote-splicing";
    "unreduced";
    "unsigned-bit-shift-right";
    "update";
    "update-in";
    "update-proxy";
    "uri?";
    "use";
    "uuid?";
    "val";
    "vals";
    "var-get";
    "var-set";
    "var?";
    "vary-meta";
    "vec";
    "vector";
    "vector-of";
    "vector?";
    "volatile!";
    "volatile?";
    "vreset!";
    "vswap!";
    "when";
    "when-first";
    "when-let";
    "when-not";
    "when-some";
    "while";
    "with-bindings";
    "with-bindings*";
    "with-in-str";
    "with-loading-context";
    "with-local-vars";
    "with-meta";
    "with-open";
    "with-out-str";
    "with-precision";
    "with-redefs";
    "with-redefs-fn";
    "xml-seq";
    "zero?";
    "zipmap";
  ]

let body_forms =
  [
    "->";
    "->>";
    "as->";
    "binding";
    "bound-fn";
    "case";
    "catch";
    "comment";
    "cond";
    "cond->";
    "cond->>";
    "condp";
    "def";
    "definterface";
    "defmethod";
    "defn";
    "defmacro";
    "defprotocol";
    "defrecord";
    "defstruct";
    "deftype";
    "do";
    "doseq";
    "dotimes";
    "doto";
    "extend";
    "extend-protocol";
    "extend-type";
    "fn";
    "for";
    "future";
    "if";
    "if-let";
    "if-not";
    "if-some";
    "let";
    "letfn";
    "locking";
    "loop";
    "ns";
    "proxy";
    "reify";
    "struct-map";
    "some->";
    "some->>";
    "try";
    "when";
    "when-first";
    "when-let";
    "when-not";
    "when-some";
    "while";
    "with-bindings";
    "with-bindings*";
    "with-in-str";
    "with-loading-context";
    "with-local-vars";
    "with-meta";
    "with-open";
    "with-out-str";
    "with-precision";
    "with-redefs";
    "with-redefs-fn";
  ]

module Stream = Mode.Stream
module Text = Mode.Text

type lexer = Base | String | Comment
type indentation = Unset | Next | Column of int
type context = { start : int; mutable indent : indentation }
type token_kind = Space | Open | Close | Symbol | Other

type state = {
  mutable lexer : lexer;
  mutable after_list_open : bool;
  mutable context : context;
  mutable parents : context list;
}

module Words = Hashtbl.Make (struct
  type t = Text.t

  let equal = Text.equal

  let hash word =
    let length = Text.length word in
    let hash = ref length in
    for i = 0 to min 11 (length - 1) do
      hash := !hash * 33 lxor Text.get word i
    done;
    !hash
end)

let word_set words =
  let set = Words.create (List.length words) in
  List.iter (fun word -> Words.replace set (Mode.text word) ()) words;
  fun word -> Words.mem set word

let is_atom = word_set atoms
let is_keyword = word_set (special_forms @ core_symbols)
let has_body = word_set body_forms
let comment_form = Mode.text "comment"

let character =
  Mode.regexp
    {|^\\(?:backspace|formfeed|newline|return|space|tab|o[0-7]{3}|[ux][0-9A-Fa-f]{4}|.)$|}

let at line pos = if pos < Text.length line then Text.get line pos else -1

let delimiter = function
  | -1 | 0x5c | 0x5b | 0x5d | 0x22 | 0x28 | 0x29 | 0x2c | 0x3b | 0x40 | 0x5e
  | 0x60 | 0x7b | 0x7d | 0x7e ->
      true
  | ch -> Stream.is_whitespace_code_unit ch

let number_delimiter ch = delimiter ch || ch = 0x23 || ch = 0x27
let digit ch = ch >= 0x30 && ch <= 0x39

let rec scan line pos stop =
  if stop (at line pos) then pos else scan line (pos + 1) stop

let number_stop line pos =
  let get = at line in
  let skip pos accepts = scan line pos (fun ch -> not (accepts ch)) in
  let sign ch = ch = 0x2b || ch = 0x2d in
  let unsigned pos = if sign (get pos) then pos + 1 else pos in
  let required pos accepts =
    let stop = skip pos accepts in
    if stop = pos then None else Some stop
  in
  let exponent pos = required (unsigned pos) digit in
  let integer = unsigned pos in
  if not (digit (get integer)) then None
  else
    let stop = skip integer digit in
    let stop =
      match get stop with
      | 0x4e | 0x4d -> Some (stop + 1)
      | 0x65 | 0x45 -> exponent (stop + 1)
      | 0x2e -> (
          let fraction = skip (stop + 1) digit in
          match get fraction with
          | 0x4d -> Some (fraction + 1)
          | 0x65 | 0x45 -> exponent (fraction + 1)
          | _ -> Some fraction)
      | 0x2f -> required (stop + 1) digit
      | 0x78 | 0x58 ->
          required (stop + 1) (fun ch ->
              digit ch
              || (ch >= 0x41 && ch <= 0x46)
              || (ch >= 0x61 && ch <= 0x66))
      | 0x72 ->
          required (stop + 1) (fun ch ->
              digit ch
              || (ch >= 0x41 && ch <= 0x5a)
              || (ch >= 0x61 && ch <= 0x7a))
      | _ -> Some stop
    in
    Option.bind stop (fun stop ->
        if number_delimiter (get stop) then Some stop else None)

let token_string stream state =
  let line = Stream.string stream in
  let rec loop pos escaped =
    match at line pos with
    | -1 -> pos
    | 0x22 when not escaped ->
        state.lexer <- Base;
        pos + 1
    | ch -> loop (pos + 1) ((not escaped) && ch = 0x5c)
  in
  Stream.set_pos stream (loop (Stream.pos stream) false);
  (Other, Some "string")

let token_comment stream state =
  let line = Stream.string stream in
  (* Upstream starts the depth at one on each callback, including new lines. *)
  let rec loop pos depth =
    match at line pos with
    | -1 -> pos
    | 0x28 -> loop (pos + 1) (depth + 1)
    | 0x29 when depth = 1 ->
        state.lexer <- Base;
        pos
    | 0x29 -> loop (pos + 1) (depth - 1)
    | _ -> loop (pos + 1) depth
  in
  Stream.set_pos stream (loop (Stream.pos stream) 1);
  (Space, Some "comment")

let base stream state =
  let line = Stream.string stream and pos = Stream.pos stream in
  let ch = at line pos in
  let styled_at stop kind style =
    Stream.set_pos stream stop;
    (kind, style)
  in
  let character_stop () =
    let next = at line (pos + 1) in
    if next = -1 then Some (pos + 1)
    else if delimiter next then
      if
        delimiter (at line (pos + 2))
        && next <> 0xa && next <> 0xd && next <> 0x2028 && next <> 0x2029
      then Some (pos + 2)
      else Some (pos + 1)
    else
      let stop = scan line (pos + 1) delimiter in
      if
        stop - pos <= 10 && Mode.test character (Text.sub line pos (stop - pos))
      then Some stop
      else None
  in
  if Stream.eat_space stream then (Space, None)
  else
    match ch with
    | -1 -> (Other, Some "error")
    | 0x2c -> styled_at (pos + 1) Space None
    | 0x22 ->
        Stream.set_pos stream (pos + 1);
        state.lexer <- String;
        token_string stream state
    | 0x28 | 0x5b | 0x7b -> styled_at (pos + 1) Open (Some "bracket")
    | 0x29 | 0x5d | 0x7d -> styled_at (pos + 1) Close (Some "bracket")
    | 0x3b ->
        Stream.skip_to_end stream;
        (Space, Some "comment")
    | 0x23 | 0x27 | 0x40 | 0x5e | 0x60 | 0x7e ->
        styled_at (pos + 1) Other (Some "meta")
    | _ -> (
        let literal =
          if ch = 0x5c then
            Option.map
              (fun stop -> (stop, "string.special"))
              (character_stop ())
          else Option.map (fun stop -> (stop, "number")) (number_stop line pos)
        in
        match literal with
        | Some (stop, style) -> styled_at stop Other (Some style)
        | None ->
            let stop = scan line (pos + 1) delimiter in
            let first = scan line pos (fun ch -> ch <> 0x2f) in
            let first = at line first in
            if delimiter ch || digit first || first = 0x23 || first = 0x27 then
              styled_at stop Other (Some "error")
            else
              let word = Text.sub line pos (stop - pos) in
              Stream.set_pos stream stop;
              if state.after_list_open && Text.equal word comment_form then (
                state.lexer <- Comment;
                token_comment stream state)
              else if ch = 0x3a || is_atom word then (Symbol, Some "atom")
              else if is_keyword word then (Symbol, Some "keyword")
              else if state.after_list_open then (Symbol, Some "builtin")
              else (Symbol, Some "variable"))

let token stream state =
  let context = state.context in
  if Stream.sol stream && (context.indent = Unset || context.indent = Next) then
    context.indent <- Column (context.start + 1);
  let kind, style =
    match state.lexer with
    | Base -> base stream state
    | String -> token_string stream state
    | Comment -> token_comment stream state
  in
  if kind <> Space then (
    let context = state.context in
    (match context.indent with
    | Unset when state.after_list_open ->
        let indent =
          if kind = Symbol && has_body (Stream.current stream) then
            Column (context.start + Stream.indent_unit stream)
          else Next
        in
        context.indent <- indent
    | Next -> context.indent <- Column (Stream.column stream)
    | Unset | Column _ -> ());
    state.after_list_open <-
      Stream.pos stream = Stream.start stream + 1
      && Text.get (Stream.string stream) (Stream.start stream) = 0x28);
  (match kind with
  | Open ->
      state.parents <- state.context :: state.parents;
      state.context <- { start = Stream.column stream; indent = Unset }
  | Close -> (
      match state.parents with
      | [] -> ()
      | context :: parents ->
          state.context <- context;
          state.parents <- parents)
  | _ -> ());
  style

let clojure =
  Mode.Parser.create ~name:"clojure"
    ~start_state:(fun _ ->
      {
        lexer = Base;
        after_list_open = false;
        context = { start = 0; indent = Column 0 };
        parents = [];
      }) (* The upstream default copier shares the current and parent frames. *)
    ~copy_state:(fun state -> { state with lexer = state.lexer })
    ~indent:(fun state _ ~unit_width:_ ->
      Some
        (match state.context.indent with
        | Column column -> column
        | Unset | Next -> state.context.start + 1))
    ~language_data:
      (Mode.data ~line:";;" ~close_brackets:[ "("; "["; "{"; "\"" ]
         ~autocomplete:(atoms @ special_forms @ core_symbols)
         [])
    token
