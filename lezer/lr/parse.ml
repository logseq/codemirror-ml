(* Ported from @lezer/lr 1.4.13, parse.ts. See LICENSE. *)
open Lezer_common
open Constants
module S = Stack.Internal
module Stream = Token.Input_stream

type table = Encoded of string | Values of int array
type 'context tokenizer = Group of int | Tokenizer of 'context Stack.t Token.t

type node_props =
  | Prop :
      (Node_prop.type_scope, 'a) Node_prop.t * (int * string) list
      -> node_props

type 'context specialize = Input.Text.t -> 'context Stack.t -> int

type 'context specializer =
  | Specializer of int * 'context specialize
  | External_specializer of int * bool * 'context specialize

type 'context spec = {
  version : int;
  states : table;
  state_data : table;
  goto : table;
  node_names : string;
  max_term : int;
  repeat_node_count : int;
  token_data : table;
  tokenizers : 'context tokenizer list;
  top_rules : (string * (int * int)) list;
  token_prec : int;
  context : 'context Stack.tracker option;
  node_props : node_props list;
  prop_sources : Node_type.prop_source list;
  skipped_nodes : int list;
  dialects : (string * int) list;
  dynamic_precedences : (int * int) list;
  specialized : 'context specializer list;
  term_names : (int * string) list option;
}

let spec ~version ~states ~state_data ~goto ~node_names ~max_term
    ~repeat_node_count ~token_data ~tokenizers ~top_rules ~token_prec ?context
    ?(node_props = []) ?(prop_sources = []) ?(skipped_nodes = [])
    ?(dialects = []) ?(dynamic_precedences = []) ?(specialized = []) ?term_names
    () =
  {
    version;
    states;
    state_data;
    goto;
    node_names;
    max_term;
    repeat_node_count;
    token_data;
    tokenizers;
    top_rules;
    token_prec;
    context;
    node_props;
    prop_sources;
    skipped_nodes;
    dialects;
    dynamic_precedences;
    specialized;
    term_names;
  }

type dialect = { enabled : bool array; disabled : bytes option }

let parse_dialect tables dialects max_term source =
  let names = String.split_on_char ' ' source in
  let dialects = Array.of_list dialects in
  let enabled = Array.map (fun (name, _) -> List.mem name names) dialects in
  let disabled = ref None in
  Array.iteri
    (fun i (_, start) ->
      if not enabled.(i) then
        let rec scan j =
          let term = Tables.data_at tables j in
          if term <> seq_end then (
            let bitmap =
              match !disabled with
              | Some bitmap -> bitmap
              | None ->
                  let bitmap = Bytes.make (max_term + 1) '\000' in
                  disabled := Some bitmap;
                  bitmap
            in
            Bytes.set bitmap term '\001';
            scan (j + 1))
        in
        scan start)
    dialects;
  { enabled; disabled = !disabled }

let allows dialect term =
  match dialect.disabled with
  | None -> true
  | Some bitmap ->
      term >= 0 && term < Bytes.length bitmap && Bytes.get bitmap term = '\000'

let dialect_enabled dialect id =
  id >= 0 && id < Array.length dialect.enabled && dialect.enabled.(id)

type 'context grammar = {
  tables : Tables.t;
  node_set : Node_set.t;
  tokenizers : 'context Stack.t Token.t array;
  top_rules : (string * (int * int)) list;
  context : 'context Stack.tracker option;
  dialects : (string * int) list;
  dialect : dialect;
  max_term : int;
  specializer_specs : 'context specializer list;
  specialize : Stream.t -> 'context Stack.t -> Token.Cached.t -> unit;
  term_names : (int, string) Hashtbl.t option;
  top : int * int;
  buffer_length : int;
  strict : bool;
  wrappers : Parser.parse_wrapper list;
}

type 'context t = { grammar : 'context grammar; parser : Parser.t }

let lookup_name grammar term =
  match grammar.term_names with
  | Some names -> Hashtbl.find_opt names term
  | None ->
      if term < 0 || term > Tables.max_node grammar.tables then
        Some (string_of_int term)
      else
        let name = Node_type.name (Node_set.get grammar.node_set term) in
        Some (if name = "" then string_of_int term else name)

exception Syntax_error of int

(* This queue also holds branches waiting at the current input position. They
   must be visited after any branches that were already waiting at that position. *)
module Worklist = struct
  type 'a t = { mutable items : 'a option array; mutable size : int }

  let create () = { items = Array.make 4 None; size = 0 }
  let get t i = Option.get t.items.(i)
  let set t i value = t.items.(i) <- Some value

  let push t value =
    if t.size = Array.length t.items then (
      let items = Array.make (2 * t.size) None in
      Array.blit t.items 0 items 0 t.size;
      t.items <- items);
    set t t.size value;
    t.size <- t.size + 1

  let truncate t size =
    Array.fill t.items size (t.size - size) None;
    t.size <- size

  let remove t i =
    let size = t.size - 1 in
    Array.blit t.items (i + 1) t.items i (size - i);
    truncate t size

  let sort_and_truncate t compare size =
    let values = List.init t.size (get t) |> List.stable_sort compare in
    truncate t 0;
    let rec keep i = function
      | value :: rest when i < size ->
          push t value;
          keep (i + 1) rest
      | _ -> ()
    in
    keep 0 values

  let exists t predicate =
    let rec scan i = i < t.size && (predicate (get t i) || scan (i + 1)) in
    scan 0
end

type reductions = {
  mutable start : int;
  mutable span : int;
  mutable count : int;
}

let note_reduction t start span =
  if t.start = start then (
    t.count <- t.count + 1;
    t.span <- span)
  else if t.span < span then (
    t.start <- start;
    t.span <- span;
    t.count <- 1)

type reused = { mutable trees : Tree.t array; mutable length : int }

let store_reused t tree =
  let last = t.length - 1 in
  if last >= 0 && t.trees.(last) == tree then last
  else
    let i = t.length in
    if i = Array.length t.trees then (
      let trees = Array.make (max 4 (2 * i)) Tree.empty in
      Array.blit t.trees 0 trees 0 i;
      t.trees <- trees);
    t.trees.(i) <- tree;
    t.length <- i + 1;
    i

type 'context driver = {
  grammar : 'context grammar;
  origin : int;
  stream : Stream.t;
  cache : 'context Token_cache.t;
  fragments : Fragment_cursor.t option;
  reused : reused;
  reductions : reductions;
  mutable active : 'context Stack.t Worklist.t;
  mutable scratch : 'context Stack.t Worklist.t;
  stopped : ('context Stack.t * int * int) Worklist.t;
  mutable parsed_pos : int;
  mutable recovering : int;
  mutable stopped_at : int option;
}

let stack_to_tree t stack =
  S.close stack;
  let g = t.grammar in
  Tree_build.build ~node_set:g.node_set ~top_id:(snd g.top)
    ~max_buffer_length:g.buffer_length
    ~reused:(Array.sub t.reused.trees 0 t.reused.length)
    ~start:t.origin
    ~length:(Stack.pos stack - t.origin)
    ~min_repeat_type:(Tables.min_repeat_term g.tables)
    (Tree_build.Cursor (S.buffer_cursor stack))

let try_reuse t stack start tree ~repeat_only =
  let grammar = t.grammar in
  let strict = S.strict_context stack and hash = S.context_hash stack in
  let min_repeat = Tables.min_repeat_term grammar.tables in
  let rec matches tree =
    let ty = Tree.node_type tree in
    let id = Node_type.id ty in
    let target =
      if
        id < 0
        || id > Tables.max_node grammar.tables
        || Node_set.get grammar.node_set id != ty
      then -1
      else Tables.get_goto grammar.tables (S.state stack) id
    in
    if
      target >= 0
      && Tree.length tree > 0
      && ((not strict)
         || Option.value (Tree.prop tree Node_prop.context_hash) ~default:0
            = hash)
    then (
      S.use_node stack tree target start;
      true)
    else if Tree.child_count tree = 0 then false
    else
      match Tree.child tree 0 with
      | offset, Tree.Node inner
        when offset <= 0
             && ((not repeat_only)
                || Node_type.id (Tree.node_type inner) >= min_repeat) ->
          matches inner
      | _ -> false
  in
  match tree with None -> false | Some tree -> matches tree

let reuse t stack start =
  match t.fragments with
  | None -> false
  | Some fragments ->
      let reduce_pos = S.reduce_pos stack in
      let reused_repeat =
        reduce_pos < start
        &&
        match
          (S.buffer_last_end stack, Fragment_cursor.last_repeat fragments)
        with
        | Some last_end, Some (repeat_pos, tree)
          when last_end <= reduce_pos && repeat_pos = reduce_pos ->
            try_reuse t stack reduce_pos (Some tree) ~repeat_only:true
        | _ -> false
      in
      reused_repeat
      || try_reuse t stack start
           (Fragment_cursor.node_at fragments start)
           ~repeat_only:false

let beyond_stop t pos =
  match t.stopped_at with None -> false | Some stop -> pos > stop

let advance_stack t stack ~split =
  let start = Stack.pos stack in
  let tables = t.grammar.tables in
  if beyond_stop t start then S.force_reduce stack
  else if reuse t stack start then true
  else
    let reduction = Tables.default_reduce tables (S.state stack) in
    if reduction <> 0 then (
      S.reduce stack reduction;
      true)
    else (
      (* Force a shallower tree for pathological input. Depth counts three
         scalar slots per frame, matching the v14 runtime limits. *)
      if S.depth stack >= 2800 * 3 then
        while S.depth stack > 2000 * 3 && S.force_reduce stack do
          ()
        done;
      Token_cache.fill t.cache stack;
      let actions = Token_cache.actions t.cache in
      let length = Token_cache.length t.cache in
      let rec apply i =
        if i = length then false
        else
          let last = i + 3 = length || not split in
          let local = if last then stack else S.split stack in
          let start_pos =
            Token_cache.token_start t.cache ~default:(Stack.pos local)
          in
          S.apply local actions.(i) actions.(i + 1) start_pos actions.(i + 2);
          if last then true
          else (
            Worklist.push
              (if Stack.pos local > start then t.scratch else t.active)
              local;
            apply (i + 3))
      in
      apply 0)

let push_dedup t stack =
  let rec scan i =
    if i = t.Worklist.size then Worklist.push t stack
    else
      let other = Worklist.get t i in
      if Stack.pos other = Stack.pos stack && S.same_state other stack then (
        if S.score other < S.score stack then Worklist.set t i stack)
      else scan (i + 1)
  in
  scan 0

let advance_fully t stack =
  let start = Stack.pos stack in
  let rec advance () =
    if not (advance_stack t stack ~split:false) then false
    else if Stack.pos stack > start then (
      push_dedup t.scratch stack;
      true)
    else advance ()
  in
  advance ()

let prefer best stack =
  match best with
  | Some previous when S.score previous >= S.score stack -> best
  | _ -> Some stack

let run_recovery t =
  let finished = ref None and restarted = ref false in
  for i = 0 to t.stopped.size - 1 do
    let stack, term, token_end = Worklist.get t.stopped i in
    let proceed =
      if not (S.dead_end stack) then true
      else if !restarted then false
      else (
        restarted := true;
        S.restart stack;
        not (advance_fully t stack))
    in
    if proceed then (
      let forced = S.split stack in
      let rec force remaining =
        if
          remaining > 0 && S.force_reduce forced && not (advance_fully t forced)
        then force (remaining - 1)
      in
      force 10;
      List.iter
        (fun inserted -> ignore (advance_fully t inserted))
        (S.recover_by_insert stack term);
      let pos = Stack.pos stack in
      if Stream.end_ t.stream > pos then (
        if token_end = pos then S.recover_by_delete stack err (token_end + 1)
        else S.recover_by_delete stack term token_end;
        push_dedup t.scratch stack)
      else finished := prefer !finished forced)
  done;
  !finished

let find_finished t =
  let best = ref None in
  for i = 0 to t.stopped.size - 1 do
    let stack, _, _ = Worklist.get t.stopped i in
    let pos = Stack.pos stack in
    if
      (pos = Stream.end_ t.stream || beyond_stop t pos)
      && Tables.state_flag t.grammar.tables (S.state stack) accepting
    then best := prefer !best stack
  done;
  !best

let compare_score a b = compare (S.score b) (S.score a)

let prune t pos =
  let next = t.scratch in
  if t.recovering > 0 then (
    let max_remaining = if t.recovering = 1 then 1 else t.recovering * 3 in
    if next.size > max_remaining then
      Worklist.sort_and_truncate next compare_score max_remaining;
    if Worklist.exists next (fun stack -> S.reduce_pos stack > pos) then
      t.recovering <- t.recovering - 1)
  else if next.size > 1 then (
    let rec scan i =
      if i < next.size - 1 then compare_rest i (Worklist.get next i) (i + 1)
    and compare_rest i stack j =
      if j >= next.size then scan (i + 1)
      else
        let other = Worklist.get next j in
        let length = S.buffer_length stack
        and other_length = S.buffer_length other in
        if S.same_state stack other || (length > 500 && other_length > 500) then
          let score_order = compare (S.score stack) (S.score other) in
          if score_order > 0 || (score_order = 0 && length > other_length) then (
            Worklist.remove next j;
            compare_rest i stack j)
          else (
            Worklist.remove next i;
            scan i)
        else compare_rest i stack (j + 1)
    in
    scan 0;
    if next.size > 12 then Worklist.sort_and_truncate next compare_score 12)

let advance t =
  let active = t.active and pos = t.parsed_pos in
  let reductions = t.reductions in
  if reductions.count > 300 && active.size = 1 then (
    let stack = Worklist.get active 0 in
    let rec force () =
      if S.force_reduce stack then
        match S.last_frame_start stack with
        | Some start when start >= reductions.start -> force ()
        | _ -> ()
    in
    force ();
    reductions.count <- 0;
    reductions.span <- 0);
  let rec visit stack =
    Token_cache.reset t.cache;
    if Stack.pos stack > pos then Worklist.push t.scratch stack
    else if advance_stack t stack ~split:true then visit stack
    else
      let token = Token_cache.main_token t.cache stack in
      Worklist.push t.stopped (stack, token.value, token.end_)
  in
  let rec schedule i =
    if i < active.size then (
      visit (Worklist.get active i);
      schedule (i + 1))
  in
  schedule 0;
  let result = if t.scratch.size = 0 then find_finished t else None in
  match result with
  | Some stack -> Partial_parse.Done (stack_to_tree t stack)
  | None -> (
      if t.scratch.size = 0 then (
        if t.grammar.strict then raise (Syntax_error pos);
        if t.recovering = 0 then t.recovering <- 5);
      let recovered =
        if t.recovering = 0 || t.stopped.size = 0 then None
        else
          let first, _, _ = Worklist.get t.stopped 0 in
          if beyond_stop t (Stack.pos first) then Some first else run_recovery t
      in
      match recovered with
      | Some stack -> Partial_parse.Done (stack_to_tree t (S.force_all stack))
      | None ->
          prune t pos;
          Worklist.truncate active 0;
          Worklist.truncate t.stopped 0;
          t.active <- t.scratch;
          t.scratch <- active;
          let next = t.active in
          let min_pos = ref (Stack.pos (Worklist.get next 0)) in
          for i = 1 to next.size - 1 do
            min_pos := min !min_pos (Stack.pos (Worklist.get next i))
          done;
          t.parsed_pos <- !min_pos;
          Partial_parse.More)

type 'context progress = Running of 'context driver | Finished of Tree.t * int

let partial driver =
  let progress = ref (Running driver) in
  let advance () =
    match !progress with
    | Finished (tree, _) -> Partial_parse.Done tree
    | Running driver ->
        let step = advance driver in
        (match step with
        | Partial_parse.More -> ()
        | Partial_parse.Done tree ->
            progress := Finished (tree, driver.parsed_pos));
        step
  in
  Partial_parse.create ~advance
    ~parsed_pos:(fun () ->
      match !progress with
      | Running driver -> driver.parsed_pos
      | Finished (_, pos) -> pos)
    ~stop_at:(fun pos ->
      match !progress with
      | Running driver -> driver.stopped_at <- Some pos
      | Finished _ -> ())

let create_partial grammar parser input fragments ranges =
  let ranges = Array.of_list ranges in
  let stream = Stream.create input ranges in
  let origin = ranges.(0).Range.from in
  let fragments =
    match fragments with
    | _ :: _ when Stream.end_ stream - origin > grammar.buffer_length * 4 ->
        Some
          (Fragment_cursor.create fragments
             ~min_repeat:(Tables.min_repeat_term grammar.tables))
    | _ -> None
  in
  let reused = { trees = [||]; length = 0 } in
  let reductions = { start = -1; span = 0; count = 0 } in
  let active = Worklist.create () in
  Worklist.push active
    (S.start ~tables:grammar.tables ~node_set:grammar.node_set ~stream ~parser
       ~tracker:grammar.context ~store_reused:(store_reused reused)
       ~big_reduction:(note_reduction reductions)
       ~dialect_enabled:(dialect_enabled grammar.dialect)
       ~get_name:(lookup_name grammar) ~state:(fst grammar.top) ~pos:origin);
  let cache =
    Token_cache.create ~stream ~tables:grammar.tables
      ~tokenizers:grammar.tokenizers ~allows:(allows grammar.dialect)
      ~specialize:grammar.specialize
  in
  partial
    {
      grammar;
      origin;
      stream;
      fragments;
      reused;
      reductions;
      cache;
      active;
      scratch = Worklist.create ();
      stopped = Worklist.create ();
      parsed_pos = 0;
      recovering = 0;
      stopped_at = None;
    }

let make_parser grammar =
  let rec parser =
    lazy
      (let base =
         Parser.create (fun input fragments ranges ->
             create_partial grammar (Lazy.force parser) input fragments ranges)
       in
       List.fold_left Parser.with_wrapper base grammar.wrappers)
  in
  { grammar; parser = Lazy.force parser }

let compile_specializers dialect max_term specs =
  match specs with
  | [] -> fun _ _ _ -> ()
  | _ -> (
      let by_term = Array.make (max_term + 1) [] in
      List.iter
        (function
          | Specializer (term, get) -> by_term.(term) <- get :: by_term.(term)
          | External_specializer (term, extend, callback) ->
              let get text stack =
                (callback text stack lsl 1) lor if extend then 1 else 0
              in
              by_term.(term) <- get :: by_term.(term))
        (List.rev specs);
      fun stream stack (token : Token.Cached.t) ->
        if token.value <= max_term then
          match by_term.(token.value) with
          | [] -> ()
          | matches ->
              let text = Stream.read stream ~from:token.start ~to_:token.end_ in
              let rec lookup = function
                | [] -> ()
                | get :: rest ->
                    let result = get text stack in
                    let term = result asr 1 in
                    if result < 0 || not (allows dialect term) then lookup rest
                    else if result land 1 = 0 then token.value <- term
                    else token.extended <- term
              in
              lookup matches)

let top_rule top_rules name =
  match List.assoc_opt name top_rules with
  | Some value -> value
  | None -> invalid_arg ("Invalid top rule name " ^ name)

let read_table ~encoded ~values:of_array = function
  | Encoded string -> encoded string
  | Values values -> of_array values

let table16 =
  read_table ~encoded:Tables.Word16.of_encoded ~values:Tables.Word16.of_array

let table32 =
  read_table ~encoded:Tables.Word32.of_encoded ~values:Tables.Word32.of_array

let deserialize (spec : _ spec) =
  if spec.version <> version then
    Error
      (Printf.sprintf "Parser version (%d) doesn't match runtime version (%d)"
         spec.version version)
  else
    try
      let names = Array.of_list (String.split_on_char ' ' spec.node_names) in
      let min_repeat_term = Array.length names in
      let max_node = min_repeat_term + spec.repeat_node_count - 1 in
      let top =
        match spec.top_rules with
        | [] -> invalid_arg "Missing top rule"
        | (_, top) :: _ -> top
      in
      let states = table32 spec.states in
      let state_data = table16 spec.state_data in
      let goto = table16 spec.goto in
      let tables =
        Tables.create ~states ~state_data ~goto ~max_node ~min_repeat_term
          ~dynamic_precedences:spec.dynamic_precedences
      in
      let props = Array.make (max_node + 1) [] in
      List.iter
        (fun (Prop (key, assignments)) ->
          List.iter
            (fun (id, value) ->
              let binding =
                Node_prop.bind key (Node_prop.deserialize key value)
              in
              props.(id) <- Node_type.Binding binding :: props.(id))
            assignments)
        spec.node_props;
      let top_nodes = Array.make (max_node + 1) false in
      let skipped = Array.make (max_node + 1) false in
      List.iter (fun (_, (_, term)) -> top_nodes.(term) <- true) spec.top_rules;
      List.iter (fun term -> skipped.(term) <- true) spec.skipped_nodes;
      let node_set =
        Node_set.create
          (Array.init (max_node + 1) (fun id ->
               let name =
                 if id < min_repeat_term then Some names.(id) else None
               in
               Node_type.define ?name ~top:top_nodes.(id) ~error:(id = err)
                 ~skipped:skipped.(id)
                 ~props:(List.rev props.(id))
                 id))
      in
      let node_set =
        if spec.prop_sources = [] then node_set
        else Node_set.extend node_set spec.prop_sources
      in
      let token_data = table16 spec.token_data in
      let precedence_data = Tables.state_data tables in
      let tokenizers =
        Array.of_list
          (List.map
             (function
               | Group id ->
                   Token.group ~data:token_data ~id ~precedence_data
                     ~precedence:spec.token_prec
               | Tokenizer tokenizer -> tokenizer)
             spec.tokenizers)
      in
      let dialect = parse_dialect tables spec.dialects spec.max_term "" in
      let specialize =
        compile_specializers dialect spec.max_term spec.specialized
      in
      let term_names =
        Option.map
          (fun names ->
            let map = Hashtbl.create (List.length names) in
            List.iter (fun (term, name) -> Hashtbl.replace map term name) names;
            map)
          spec.term_names
      in
      Ok
        (make_parser
           {
             tables;
             node_set;
             context = spec.context;
             tokenizers;
             top_rules = spec.top_rules;
             dialects = spec.dialects;
             dialect;
             max_term = spec.max_term;
             specialize;
             specializer_specs = spec.specialized;
             term_names;
             top;
             buffer_length = Tree_build.default_buffer_length;
             strict = false;
             wrappers = [];
           })
    with Invalid_argument error -> Error error

let configure ?props ?top ?tokenizers ?specializers ?context_tracker ?dialect
    ?strict ?wrap ?buffer_length (t : _ t) =
  let grammar = t.grammar in
  let replace replacements value =
    match List.find_opt (fun (from, _) -> from == value) replacements with
    | Some (_, to_) -> to_
    | None -> value
  in
  let node_set =
    match props with
    | None -> grammar.node_set
    | Some props -> Node_set.extend grammar.node_set props
  in
  let top =
    match top with
    | None | Some "" -> grammar.top
    | Some name -> top_rule grammar.top_rules name
  in
  let tokenizers =
    match tokenizers with
    | None -> grammar.tokenizers
    | Some entries -> Array.map (replace entries) grammar.tokenizers
  in
  let specializer_specs =
    match specializers with
    | None -> grammar.specializer_specs
    | Some replacements ->
        List.map
          (function
            | Specializer _ as spec -> spec
            | External_specializer (term, extend, callback) ->
                External_specializer
                  (term, extend, replace replacements callback))
          grammar.specializer_specs
  in
  let context =
    match context_tracker with
    | None -> grammar.context
    | Some _ as tracker -> tracker
  in
  let dialect =
    match dialect with
    | None | Some "" -> grammar.dialect
    | Some source ->
        parse_dialect grammar.tables grammar.dialects grammar.max_term source
  in
  let specialize =
    if
      dialect == grammar.dialect
      && specializer_specs == grammar.specializer_specs
    then grammar.specialize
    else compile_specializers dialect grammar.max_term specializer_specs
  in
  let wrappers =
    match wrap with
    | None -> grammar.wrappers
    | Some wrap -> grammar.wrappers @ [ wrap ]
  in
  make_parser
    {
      grammar with
      node_set;
      top;
      tokenizers;
      specializer_specs;
      context;
      dialect;
      specialize;
      wrappers;
      strict = Option.value strict ~default:grammar.strict;
      buffer_length = Option.value buffer_length ~default:grammar.buffer_length;
    }

let as_parser t = t.parser
let has_wrappers (t : _ t) = t.grammar.wrappers <> []
let node_set (t : _ t) = t.grammar.node_set
let top_node (t : _ t) = Node_set.get t.grammar.node_set (snd t.grammar.top)
let get_name (t : _ t) = lookup_name t.grammar

let start_parse ?fragments ?ranges t =
  Parser.start_parse ?fragments ?ranges t.parser

let parse ?fragments ?ranges t = Parser.parse ?fragments ?ranges t.parser
