open Lezer_common
open Lezer_lr

(* v14 output of @lezer/generator 1.8.1 for:
   @top Document { Record* }
   Record { (Word | Number) ";" }
   @external tokens words from "./token" { Word }
   @tokens { Number { @digit+ } }
*)
let word_tokenizer observe =
  let module Stream = Token.Input_stream in
  Token.external_ (fun input stack ->
      observe stack;
      let letter code = code >= 97 && code <= 122 in
      if letter (Stream.next input) then (
        while letter (Stream.advance input) do
          ()
        done;
        Stream.accept_token input 1))

let parser ?context words =
  let spec =
    Parse.spec ~version:14
      ~states:
        (Encoded "tQQOROOOYOQO'#C_OOOP'#Ca'#CaQQOROOOOOP,58y,58yOOOP-E6_-E6_")
      ~state_data:(Encoded "_~OPPOSPO~OVSO~O")
      ~goto:(Encoded "aUPPPVPZTQORQRORTR")
      ~node_names:"⚠ Word Document Record Number" ~max_term:7
      ~repeat_node_count:1 ~token_data:(Encoded "f~RQ!Q![X!]!^a~^PS~!Q![X~fOV~")
      ~tokenizers:[ Tokenizer words; Group 0 ]
      ~top_rules:[ ("Document", (0, 2)) ]
      ~skipped_nodes:[ 0 ] ~token_prec:0 ?context ()
  in
  match Parse.deserialize spec with
  | Ok parser -> Parse.configure ~buffer_length:256 ~strict:true parser
  | Error error -> failwith error

module Tree_ids = Hashtbl.Make (struct
  type t = Tree.t

  let hash = Tree.identity_hash
  let equal a b = a == b
end)

let shared_length original edited =
  let previous = Tree_ids.create 256 in
  let fold_children visit initial tree =
    let acc = ref initial in
    for i = 0 to Tree.child_count tree - 1 do
      match Tree.child tree i with
      | _, Tree.Buffer _ -> ()
      | _, Tree.Node child -> acc := visit !acc child
    done;
    !acc
  in
  let rec register () tree =
    Tree_ids.replace previous tree ();
    fold_children register () tree
  in
  let rec sum total tree =
    if Tree_ids.mem previous tree then total + Tree.length tree
    else fold_children sum total tree
  in
  register () original;
  sum 0 edited

let input text = Input.of_text (Input.Text.of_utf8 text)

let sample parser rows =
  let row = "abcdef;" in
  let prefix = String.concat "" (List.init (rows / 2) (fun _ -> row)) in
  let suffix = String.concat "" (List.init ((rows / 2) - 1) (fun _ -> row)) in
  let original = Parse.parse parser (input (prefix ^ "abcdef;" ^ suffix)) in
  let from = String.length prefix in
  let edited = input (prefix ^ "123456;" ^ suffix) in
  let fragments =
    Fragment.apply_changes
      (Fragment.add_tree original)
      [ { from_a = from; to_a = from + 6; from_b = from; to_b = from + 6 } ]
  in
  (original, edited, fragments)

let check rows =
  let calls = ref 0 in
  let parser = parser (word_tokenizer (fun _ -> incr calls)) in
  let original, edited, fragments = sample parser rows in
  let full () = Parse.parse parser edited in
  let incremental () = Parse.parse ~fragments parser edited in
  calls := 0;
  let clean = full () in
  let full_calls = !calls in
  calls := 0;
  let updated = incremental () in
  let incremental_calls = !calls in
  let shared = shared_length original updated in
  let length = Tree.length clean in
  if
    Tree.to_string clean <> Tree.to_string updated
    || Tree.length updated <> length
    || shared * 10 < length * 9
    || incremental_calls * 10 > full_calls
  then
    failwith
      (Printf.sprintf
         "LR reparse differs or reuses too little (%d/%d units shared, %d/%d \
          calls)"
         shared length incremental_calls full_calls);
  Printf.printf
    "Lezer LR: %d units, %d shared, tokenizer calls %d full / %d edited\n%!"
    length shared full_calls incremental_calls;
  (full, incremental)

let check_context () =
  let inactive = ref 0 and reuses = ref 0 in
  let context =
    Stack.tracker ~start:true
      ~hash:(function true -> 1 | false -> 2)
      ~shift:(fun active term _ _ -> active && term <> 4)
      ~reuse:(fun active _ _ _ ->
        incr reuses;
        active)
      ()
  in
  let tokenizer =
    word_tokenizer (fun stack ->
        match Stack.context stack with
        | Some true -> ()
        | Some false -> incr inactive
        | None -> failwith "Tokenizer has no registered LR context")
  in
  let parser = parser ~context tokenizer in
  let _, edited, fragments = sample parser 2048 in
  let full = Parse.parse parser edited in
  let full_inactive = !inactive in
  inactive := 0;
  let incremental = Parse.parse ~fragments parser edited in
  (* The reference runtime tokenizes the full suffix after the context
     changes, while reusing eligible nodes in the prefix. *)
  if
    full_inactive <> 1024 || !inactive <> full_inactive || !reuses = 0
    || Tree.to_string full <> Tree.to_string incremental
  then failwith "Strict LR context allowed reuse across a changed hash"

let check_long_token () =
  let parser = parser (word_tokenizer (fun _ -> ())) in
  let length = 100_000 in
  let tree = Parse.parse parser (input (String.make length '1' ^ ";")) in
  if
    Tree.length tree <> length + 1
    || Tree.to_string tree <> "Document(Record(Number))"
  then failwith "Long LR token did not reach its accepting state"

let measure ~now ~allocated ~label ~rounds parse =
  let run () =
    for _ = 1 to rounds do
      ignore (Sys.opaque_identity (parse ()))
    done
  in
  let start = now () in
  run ();
  let seconds = now () -. start in
  let bytes = allocated run /. float_of_int rounds in
  Printf.printf "%s: %.3f ms/parse, %.0f bytes/parse\n%!" label
    (seconds *. 1000. /. float_of_int rounds)
    bytes

let run ~now ~allocated ~allocation_label =
  let benchmark = Array.exists (String.equal "--benchmark") Sys.argv in
  if not benchmark then (
    check_context ();
    check_long_token ());
  List.iter
    (fun rows ->
      let full, incremental = check rows in
      if benchmark then (
        Printf.printf "Allocation: %s\n%!" allocation_label;
        measure ~now ~allocated ~label:"Full" ~rounds:10 full;
        measure ~now ~allocated ~label:"Incremental" ~rounds:100 incremental))
    [ 2048; 8192 ]
