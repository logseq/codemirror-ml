(* Ported from @lezer/common 1.5.7 test/test-mix.ts.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT license. *)

open Lezer_common

let top = Node_type.define ~name:"Top" ~top:true 0
let region = Node_type.define ~name:"Region" 1
let inner = Node_type.define ~name:"Inner" 2
let leaf typ length = Tree.make typ [||] ~length
let input doc = Input.of_text (Input.Text.of_utf8 doc)

let done_parse tree =
  let stop = ref None in
  Partial_parse.create
    ~advance:(fun () -> Partial_parse.Done (tree ()))
    ~parsed_pos:(fun () -> Option.value !stop ~default:1_000_000_000)
    ~stop_at:(fun pos -> stop := Some pos)

let first_range = function
  | [] -> failwith "expected a parse range"
  | first :: _ -> first

let region_parser () =
  Parser.create (fun input fragments ranges ->
      done_parse (fun () ->
          let range : Range.t = first_range ranges in
          let text = Input.read input ~from:range.from ~to_:range.to_ in
          let length = Input.Text.length text in
          let rec find_unit unit pos =
            if pos = length || Input.Text.get text pos = unit then pos
            else find_unit unit (pos + 1)
          in
          let find_reused from to_ (f : Fragment.t) =
            let rec find child =
              if child = Tree.child_count f.tree then None
              else
                match Tree.child f.tree child with
                | pos, Tree.Node node
                  when pos = from + f.offset && Tree.length node = to_ - from ->
                    Some node
                | _ -> find (child + 1)
            in
            if f.from <= from && f.to_ >= to_ then find 0 else None
          in
          let rec collect_region acc pos =
            let from = find_unit (Char.code '{') pos in
            if from = length then acc
            else
              let close = find_unit (Char.code '}') (from + 1) in
              if close = length then acc
              else
                let to_ = close + 1 in
                let node =
                  List.fold_left
                    (fun previous fragment ->
                      match find_reused from to_ fragment with
                      | Some _ as found -> found
                      | None -> previous)
                    None fragments
                in
                let node =
                  match node with
                  | Some reused -> reused
                  | None -> leaf region (to_ - from)
                in
                collect_region ((from, Tree.Node node) :: acc) to_
          in
          Tree.make top (Array.of_list (List.rev (collect_region [] 0))) ~length))

let inner_parser =
  Parser.create (fun _input _fragments ranges ->
      done_parse (fun () ->
          let first : Range.t = first_range ranges in
          let last = List.fold_left (fun _ range -> range) first ranges in
          leaf inner (last.to_ - first.from)))

let nests = ref 0

let wrap =
  Mix.parse_mixed (fun node _input ->
      if Syntax_node.node_type node == region then (
        incr nests;
        Some { Mix.parser = inner_parser; overlay = None; bracketed = false })
      else None)

let start_mixed ?(wrapper = wrap) ?(fragments = []) doc =
  let input = input doc in
  let ranges = [ Range.make ~from:0 ~to_:(Input.length input) ] in
  wrapper
    (Parser.start_parse ~fragments (region_parser ()) input)
    input fragments ranges

let rec finish parse =
  match Partial_parse.advance parse with
  | More -> finish parse
  | Done tree -> tree

let parse doc fragments stop =
  let p = start_mixed ~fragments doc in
  Partial_parse.stop_at p stop;
  finish p

let region_at tree pos =
  let rec find i =
    if i = Tree.child_count tree then failwith "region not found"
    else
      match Tree.child tree i with
      | from, Tree.Node node when from = pos -> node
      | _ -> find (i + 1)
  in
  find 0

let iter_regions f tree =
  for i = 0 to Tree.child_count tree - 1 do
    match Tree.child tree i with
    | from, Tree.Node node -> f from node
    | _, Tree.Buffer _ -> failwith "unexpected packed region"
  done

let require_mount node =
  match Tree.prop node Tree.mounted with
  | Some mount -> mount
  | None -> failwith "expected mounted parse"

let repeated n text =
  let buffer = Buffer.create (n * String.length text) in
  for _ = 1 to n do
    Buffer.add_string buffer text
  done;
  Buffer.contents buffer

let many_regions n = repeated n "{ab} "

let reuses_inner_parses_after_an_edit_in_a_stopped_parse () =
  let regions = 400 in
  let doc = repeated regions "{abcdefgh} " in
  let length = String.length doc in
  let stop = length / 2 and edit = 225 and probe = 440 in
  nests := 0;
  let tree1 = parse doc [] stop in
  assert (!nests = regions / 2);
  let mount = require_mount (region_at tree1 probe) in
  let doc2 =
    String.sub doc 0 edit ^ "x" ^ String.sub doc edit (length - edit)
  in
  let fragments =
    Fragment.apply_changes
      (Fragment.add_tree ~partial:true tree1)
      [
        { Fragment.from_a = edit; to_a = edit; from_b = edit; to_b = edit + 1 };
      ]
  in
  nests := 0;
  let tree2 = parse doc2 fragments (stop + 1) in
  assert (!nests = 1);
  assert (require_mount (region_at tree2 (probe + 1)) == mount)

let finds_nested_regions_over_several_advance_calls () =
  let regions = 5000 in
  let p = start_mixed (many_regions regions) in
  let most = ref 0 in
  nests := 0;
  let rec advance () =
    let before = !nests in
    let step = Partial_parse.advance p in
    most := max !most (!nests - before);
    match step with More -> advance () | Done tree -> tree
  in
  let tree = advance () in
  assert (!nests = regions);
  assert (!most < regions);
  iter_regions (fun _ node -> ignore (require_mount node)) tree

let never_moves_parsed_pos_backwards () =
  let doc = many_regions 5000 in
  let p = start_mixed doc in
  let rec advance last =
    match Partial_parse.advance p with
    | More ->
        let pos = Partial_parse.parsed_pos p in
        assert (pos >= last);
        advance pos
    | Done _ -> assert (Partial_parse.parsed_pos p = String.length doc)
  in
  advance 0

let can_be_stopped_while_finding_nested_regions () =
  let doc = many_regions 5000 in
  let p = start_mixed doc in
  nests := 0;
  while not (!nests > 0 && Partial_parse.parsed_pos p > 0) do
    match Partial_parse.advance p with
    | More -> ()
    | Done _ -> failwith "scan already completed"
  done;
  let stop = Partial_parse.parsed_pos p in
  assert (stop < String.length doc);
  Partial_parse.stop_at p stop;
  let tree = finish p in
  iter_regions
    (fun from node ->
      assert (Option.is_some (Tree.prop node Tree.mounted) = (from < stop)))
    tree

let keeps_overlay_ranges_when_finding_nested_regions_takes_several_steps () =
  let wrapper =
    Mix.parse_mixed (fun node _input ->
        if Syntax_node.node_type node == top then
          Some
            {
              Mix.parser = inner_parser;
              overlay =
                Some
                  (Predicate
                     (fun node ->
                       if Syntax_node.node_type node == region then Include
                       else Skip));
              bracketed = false;
            }
        else None)
  in
  let regions = 5000 in
  let p = start_mixed ~wrapper (many_regions regions) in
  let rec advance steps =
    match Partial_parse.advance p with
    | More -> advance (steps + 1)
    | Done tree ->
        assert (steps > 2);
        let mount = require_mount tree in
        assert (
          Option.fold ~none:false
            ~some:(fun ranges -> List.length ranges = regions)
            mount.overlay)
  in
  advance 0

let mounts_shared_hosts_without_mutating_the_base_tree () =
  let shared = leaf region 1 in
  let base =
    Tree.make top [| (0, Tree.Node shared); (2, Tree.Node shared) |] ~length:3
  in
  let outer = Parser.create (fun _ _ _ -> done_parse (fun () -> base)) in
  let wrapper =
    Mix.parse_mixed (fun node _ ->
        if Syntax_node.node_type node == region then
          Some
            {
              Mix.parser = inner_parser;
              overlay = None;
              bracketed = Syntax_node.from node = 2;
            }
        else None)
  in
  let result = Parser.parse (Parser.with_wrapper outer wrapper) (input "abc") in
  let first = require_mount (region_at result 0) in
  let second = require_mount (region_at result 2) in
  assert (not first.bracketed);
  assert second.bracketed;
  assert (region_at base 0 == shared && region_at base 2 == shared);
  assert (Option.is_none (Tree.prop shared Tree.mounted))

let preserves_ranges_when_overlay_descendants_are_reused () =
  let calls = ref 0 in
  let wrapper =
    Mix.parse_mixed (fun node _ ->
        if Syntax_node.node_type node == top then
          Some
            {
              Mix.parser = inner_parser;
              overlay =
                Some
                  (Predicate
                     (fun _ ->
                       incr calls;
                       Include));
              bracketed = false;
            }
        else None)
  in
  let regions = 200 in
  let doc = many_regions regions in
  let earlier = finish (start_mixed ~wrapper doc) in
  assert (!calls = regions);
  calls := 0;
  let reused =
    finish (start_mixed ~wrapper ~fragments:(Fragment.add_tree earlier) doc)
  in
  assert (!calls = 0);
  assert ((require_mount earlier).overlay = (require_mount reused).overlay)

let run () =
  [
    ( "reuses inner parses after an edit in a stopped parse",
      reuses_inner_parses_after_an_edit_in_a_stopped_parse );
    ( "finds nested regions over several advance calls",
      finds_nested_regions_over_several_advance_calls );
    ("never moves parsedPos backwards", never_moves_parsed_pos_backwards);
    ( "can be stopped while finding nested regions",
      can_be_stopped_while_finding_nested_regions );
    ( "keeps overlay ranges when finding nested regions takes several steps",
      keeps_overlay_ranges_when_finding_nested_regions_takes_several_steps );
    ( "mounts shared hosts without mutating the base tree",
      mounts_shared_hosts_without_mutating_the_base_tree );
    ( "preserves ranges when overlay descendants are reused",
      preserves_ranges_when_overlay_descendants_are_reused );
  ]
  |> List.iter (fun (name, test) ->
      try test ()
      with exn ->
        failwith ("parseMixed › " ^ name ^ ": " ^ Printexc.to_string exn))
