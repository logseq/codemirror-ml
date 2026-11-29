open Codemirror_perf

type state = {
  text : bytes;
  positions : Workload.span array;
  mutable checksum : int;
  mutable positions_visited : int;
}

let smoke size =
  let prepare ~iterations =
    let text = Workload.document ~seed:42 ~line_width:80 ~units:size in
    {
      text = Bytes.of_string text;
      positions =
        Workload.spans ~seed:31 ~count:iterations ~length:(size - 1)
          ~max_width:0;
      checksum = 0;
      positions_visited = 0;
    }
  in
  let run state ~iterations =
    for index = 0 to iterations - 1 do
      let position = state.positions.(index).from in
      let old = Bytes.get state.text position in
      Bytes.set state.text position (if old = 'X' then 'Y' else 'X');
      state.checksum <- ((state.checksum * 31) + Char.code old) land 0xffffff;
      state.positions_visited <- state.positions_visited + 1
    done
  in
  let observe state : Bench.observation =
    (* Exercise identity collisions and duplicate visits in the harness probe. *)
    let reused = ref 0 in
    let sharing =
      Sharing.measure ~key:(fun _ -> 0) ~iter_nodes:List.iter
        ~before:[ reused; ref 0; reused ] ~after:[ ref 0; reused ]
    in
    {
      checksum = state.checksum;
      counters = [ ("positions_visited", state.positions_visited) ];
      sharing = Some sharing;
    }
  in
  Bench.Case
    { name = "harness/smoke"; size; size_unit = "utf16_units"; prepare; run; observe }

let all =
  List.map smoke [ 16_384; 65_536; 262_144 ]
  @ State_line_bounds.cases @ Lezer_highlight_workload.cases
