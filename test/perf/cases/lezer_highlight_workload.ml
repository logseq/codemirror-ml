open Lezer_common
open Codemirror_ml_lezer_highlight.Highlight
open Codemirror_perf

let packed_tree length =
  let block_size = 512 in
  let source =
    match
      style_tags
        [
          ("Frame/String", [ Tags.string ]); ("Frame/Comment", [ Tags.comment ]);
        ]
    with
    | Ok source -> source
    | Error _ -> failwith "Benchmark selectors are valid"
  in
  let top = Node_type.define ~name:"Document" ~top:true 0 in
  let set =
    Node_set.create
      [|
        top;
        Node_type.define ~name:"Frame" 1;
        Node_type.define ~name:"String" 2;
        Node_type.define ~name:"Comment" 3;
      |]
    |> fun set -> Node_set.extend set [ source ]
  in
  let records = Array.make (4 * (block_size + 1)) 0 in
  records.(0) <- 1;
  records.(2) <- block_size;
  records.(3) <- Array.length records;
  for i = 0 to block_size - 1 do
    let index = 4 * (i + 1) in
    records.(index) <- 2 + (i mod 2);
    records.(index + 1) <- i;
    records.(index + 2) <- i + 1;
    records.(index + 3) <- index + 4
  done;
  let block = Tree.Buffer (Tree_buffer.make set records ~length:block_size) in
  let children =
    Array.init (length / block_size) (fun i -> (i * block_size, block))
  in
  Tree.make top children ~length

type state = {
  tree : Tree.t;
  highlighters : Highlighter.t list;
  expected_spans : int;
  mutable spans : int;
}

let packed_highlight size =
  let prepare ~iterations =
    {
      tree = packed_tree size;
      highlighters = [ Highlighter.class_ ];
      expected_spans = size * iterations;
      spans = 0;
    }
  in
  let run state ~iterations =
    let put_style _ _ _ = state.spans <- state.spans + 1 in
    for _ = 1 to iterations do
      highlight_tree ~put_style state.tree state.highlighters
    done
  in
  let observe state : Bench.observation =
    if state.spans <> state.expected_spans then
      failwith "Unexpected packed highlight span count";
    {
      checksum = state.spans;
      counters = [ ("highlighted_tokens", state.spans) ];
      sharing = None;
    }
  in
  Bench.Case
    {
      name = "highlight/packed-selectors";
      size;
      size_unit = "tokens";
      prepare;
      run;
      observe;
    }

let cases = List.map packed_highlight [ 16_384; 65_536; 262_144 ]
