(* Adapted from Lezer Common's tree.ts at
   885cff0d1b1623eb4c684ae2dda0e14624cb4543.
   Copyright (C) 2018 by Marijn Haverbeke and others. MIT license. *)

module Buffer_cursor = struct
  type entry = { id : int; start : int; end_ : int; size : int }

  type t = {
    pos : unit -> int;
    current : unit -> entry;
    next : unit -> unit;
    fork : unit -> t;
  }

  let make ~pos ~current ~next ~fork = { pos; current; next; fork }
  let pos t = t.pos ()
  let current t = t.current ()
  let next t = t.next ()
  let fork t = t.fork ()

  let of_array buffer =
    let rec at position =
      let index = ref position in
      make
        ~pos:(fun () -> !index)
        ~current:(fun () ->
          let i = !index in
          {
            id = buffer.(i - 4);
            start = buffer.(i - 3);
            end_ = buffer.(i - 2);
            size = buffer.(i - 1);
          })
        ~next:(fun () -> index := !index - 4)
        ~fork:(fun () -> at !index)
    in
    at (Array.length buffer)
end

type buffer = Flat of int array | Cursor of Buffer_cursor.t

let default_buffer_length = 1024
let branch_factor = 8
let depth_cutoff = 2500

let child_length = function
  | Tree.Node node -> Tree.length node
  | Tree.Buffer buffer -> Tree_buffer.length buffer

module Tree_sizes = Hashtbl.Make (struct
  type t = Tree.t

  let equal a b = a == b
  let hash = Tree.identity_hash
end)

let make_node_size () =
  (* Their type determines the weight of anonymous trees. Keep the cache
     within one build or balance operation so it cannot retain old trees. *)
  let sizes = lazy (Tree_sizes.create 16) in
  let rec node_size balance_type = function
    | Tree.Node node
      when Node_type.is_anonymous balance_type
           && Tree.node_type node == balance_type -> (
        let sizes = Lazy.force sizes in
        match Tree_sizes.find_opt sizes node with
        | Some size -> size
        | None ->
            let count = Tree.child_count node in
            let rec count_same_type i =
              i = count
              ||
              match snd (Tree.child node i) with
              | Tree.Node child when Tree.node_type child == balance_type ->
                  count_same_type (i + 1)
              | _ -> false
            in
            if count = 0 || not (count_same_type 0) then 1
            else
              let size = ref 1 in
              for i = 0 to count - 1 do
                size := !size + node_size balance_type (snd (Tree.child node i))
              done;
              Tree_sizes.replace sizes node !size;
              !size)
    | _ -> 1
  in
  node_size

let balance_range node_size ~make_top ~make_inner children ~length =
  let rec balance children first last start length make =
    let total = ref 0 in
    for i = first to last - 1 do
      total := !total + node_size (snd children.(i))
    done;
    let max_child =
      int_of_float
        (ceil (float_of_int !total *. 1.5 /. float_of_int branch_factor))
    in
    let grouped = ref [] in
    let rec divide children first last offset =
      let rec extend i size =
        if i = last then (i, size)
        else
          let next_size = size + node_size (snd children.(i)) in
          if next_size >= max_child then (i, size) else extend (i + 1) next_size
      in
      let rec loop i =
        if i < last then (
          let group_start, child = children.(i) in
          let stop, size = extend (i + 1) (node_size child) in
          let position = group_start + offset - start in
          (if stop > i + 1 then
             let pos, last_child = children.(stop - 1) in
             let length = pos + child_length last_child - group_start in
             let inner =
               balance children i stop group_start length make_inner
             in
             grouped := (position, Tree.Node inner) :: !grouped
           else
             match child with
             | Tree.Node node when size > max_child ->
                 divide (Tree.children node) 0 (Tree.child_count node)
                   (group_start + offset)
             | _ -> grouped := (position, child) :: !grouped);
          loop stop)
      in
      loop first
    in
    divide children first last 0;
    make (Array.of_list (List.rev !grouped)) ~length
  in
  balance children 0 (Array.length children) 0 length make_top

let balance ?(make_tree = Tree.make Node_type.none) tree =
  if Tree.child_count tree <= branch_factor then tree
  else
    let make_top =
      Tree.make ~props:(Tree.prop_values tree) (Tree.node_type tree)
    in
    balance_range
      (make_node_size () Node_type.none)
      ~make_top ~make_inner:make_tree (Tree.children tree)
      ~length:(Tree.length tree)

type record_kind =
  | Node_record
  | Reuse
  | Context_change
  | Look_ahead
  | Unknown_marker

let record_kind = function
  | -1 -> Reuse
  | -3 -> Context_change
  | -4 -> Look_ahead
  | size when size >= 0 -> Node_record
  | _ -> Unknown_marker

type packed_range = { slots : int; origin : int; skipped : int }
type children = (int * Tree.child) list

type repeat_group = {
  mutable boundary : children;
  mutable end_ : int;
  mutable look_ahead : int;
}

type tree_frame = {
  entry : Buffer_cursor.entry;
  position : int;
  stop : int;
  depth : int;
  node_type : Node_type.t;
  end_look_ahead : int;
  end_context : int;
  children : children ref;
  group : repeat_group option;
}

let build ?(start = 0) ?(buffer_start = 0) ?length
    ?(max_buffer_length = default_buffer_length) ?(reused = [||])
    ?min_repeat_type ~node_set ~top_id buffer =
  let open Buffer_cursor in
  let types id = Node_set.get node_set id in
  let min_repeat_type =
    match min_repeat_type with
    | Some id -> id
    | None -> Array.length (Node_set.types node_set)
  in
  let cursor =
    match buffer with Flat array -> of_array array | Cursor cursor -> cursor
  in
  let context_hash = ref 0 in
  let look_ahead = ref 0 in
  let node_size = make_node_size () in
  let make_tree node_type children ~length ~look_ahead ~context_hash =
    let props =
      if context_hash = 0 then []
      else [ Node_prop.bind Node_prop.context_hash context_hash ]
    in
    let props =
      if look_ahead <= 25 then props
      else Node_prop.bind Node_prop.look_ahead look_ahead :: props
    in
    Tree.make ~props node_type children ~length
  in
  let make_balanced node_type children ~length =
    let last_index = Array.length children - 1 in
    let make look_ahead =
      let rec first_context i =
        if i > last_index then 0
        else
          match snd children.(i) with
          | Tree.Node child ->
              Option.value (Tree.prop child Node_prop.context_hash) ~default:0
          | Tree.Buffer _ -> first_context (i + 1)
      in
      make_tree node_type children ~length ~look_ahead
        ~context_hash:(first_context 0)
    in
    if last_index < 0 then make 0
    else
      match children.(last_index) with
      | _, Tree.Node child
        when last_index = 0
             && Tree.node_type child == node_type
             && Tree.length child = length ->
          child
      | position, Tree.Node child ->
          let look_ahead =
            match Tree.prop child Node_prop.look_ahead with
            | Some distance when distance <> 0 ->
                position + Tree.length child + distance - length
            | _ -> 0
          in
          make look_ahead
      | _, Tree.Buffer _ -> make 0
  in
  let find_buffer min_pos in_repeat =
    let scan = fork cursor in
    let min_start = (current scan).end_ - max_buffer_length in
    let empty = { slots = 0; origin = 0; skipped = 0 } in
    (* Only boundaries of the active repeat and complete sibling groups
       can end a packed range inside a repeat. *)
    let finish scanned valid =
      let chosen =
        if Option.is_none in_repeat || pos cursor - scanned.slots = min_pos then
          scanned
        else valid
      in
      if chosen.slots > 4 then Some chosen else None
    in
    let rec scan_descendants stop skipped =
      if pos scan <= stop then Some skipped
      else
        let entry = current scan in
        match record_kind entry.size with
        | Reuse | Unknown_marker -> None
        | kind ->
            next scan;
            let skipped =
              if kind <> Node_record || entry.id >= min_repeat_type then
                skipped + 4
              else skipped
            in
            scan_descendants stop skipped
    in
    let rec scan_siblings scanned valid =
      if pos scan <= min_pos then finish scanned valid
      else
        let entry = current scan in
        if Some entry.id = in_repeat && entry.size >= 0 then (
          next scan;
          scan_siblings
            {
              scanned with
              slots = scanned.slots + 4;
              skipped = scanned.skipped + 4;
            }
            scanned)
        else
          let stop = pos scan - entry.size in
          if entry.size < 0 || stop < min_pos || entry.start < min_start then
            finish scanned valid
          else
            let skipped = if entry.id >= min_repeat_type then 4 else 0 in
            next scan;
            match scan_descendants stop skipped with
            | None -> finish scanned valid
            | Some skipped ->
                scan_siblings
                  {
                    slots = scanned.slots + entry.size;
                    origin = entry.start;
                    skipped = scanned.skipped + skipped;
                  }
                  valid
    in
    scan_siblings empty empty
  in
  let write_quad data offset ~origin ~end_index entry =
    (* Lezer writes these fields into a Uint16Array. *)
    data.(offset) <- entry.id land 0xffff;
    data.(offset + 1) <- (entry.start - origin) land 0xffff;
    data.(offset + 2) <- (entry.end_ - origin) land 0xffff;
    data.(offset + 3) <- end_index land 0xffff
  in
  let take_buffer end_ packed =
    let data = Array.make (packed.slots - packed.skipped) 0 in
    let stop = pos cursor - packed.slots in
    let write entry index end_index =
      write_quad data (index - 4) ~origin:packed.origin ~end_index entry
    in
    (* Read descendants first, then write their parent just before them. A
       stack of pending parents avoids recursion on short but deep trees. *)
    let rec copy index pending =
      match pending with
      | (entry, node_stop, end_index) :: rest when pos cursor <= node_stop ->
          write entry index end_index;
          copy (index - 4) rest
      (* A zero-depth reduction can claim the lookahead marker just before
         its parent's packed range. Finish a pending node before stopping. *)
      | [] when pos cursor <= stop -> ()
      | _ -> (
          let entry = current cursor in
          next cursor;
          match record_kind entry.size with
          | Node_record when entry.id < min_repeat_type ->
              if entry.size > 4 then
                let node_stop = pos cursor - (entry.size - 4) in
                copy index ((entry, node_stop, index) :: pending)
              else (
                write entry index index;
                copy (index - 4) pending)
          | Context_change ->
              context_hash := entry.id;
              copy index pending
          | Look_ahead ->
              look_ahead := entry.id;
              copy index pending
          | _ -> copy index pending)
    in
    copy (Array.length data) [];
    Tree.Buffer (Tree_buffer.make node_set data ~length:(end_ - packed.origin))
  in
  let take_flat_node parent_start min_pos children =
    (* At the depth cutoff only terminal records are retained, in flat chunks. *)
    let rec collect stop_at count end_ entries =
      if pos cursor <= min_pos then (count, end_, entries)
      else
        let entry = current cursor in
        if entry.size > 4 then (
          next cursor;
          collect stop_at count end_ entries)
        else if stop_at >= 0 && entry.start < stop_at then (count, end_, entries)
        else (
          next cursor;
          let stop_at =
            if stop_at < 0 then entry.end_ - max_buffer_length else stop_at
          in
          let end_ = if count = 0 then entry.end_ else end_ in
          collect stop_at (count + 1) end_ (entry :: entries))
    in
    match collect (-1) 0 0 [] with
    | _, _, [] -> ()
    | count, end_, (first :: _ as entries) ->
        let data = Array.make (count * 4) 0 in
        List.iteri
          (fun i entry ->
            write_quad data (i * 4) ~origin:first.start
              ~end_index:((i + 1) * 4)
              entry)
          entries;
        let buffer =
          Tree_buffer.make node_set data ~length:(end_ - first.start)
        in
        children :=
          (first.start - parent_start, Tree.Buffer buffer) :: !children
  in
  let take_node entry parent_start min_pos children in_repeat depth =
    let position = entry.start - parent_start in
    match record_kind entry.size with
    | Reuse ->
        next cursor;
        children := (position, Tree.Node reused.(entry.id)) :: !children;
        None
    | Context_change ->
        next cursor;
        context_hash := entry.id;
        None
    | Look_ahead ->
        next cursor;
        look_ahead := entry.id;
        None
    | Unknown_marker ->
        next cursor;
        invalid_arg
          (Printf.sprintf "Tree_build.build: unrecognized record size %d"
             entry.size)
    | Node_record -> (
        let packed =
          if entry.end_ - entry.start <= max_buffer_length then
            find_buffer min_pos in_repeat
          else None
        in
        match packed with
        | Some packed ->
            let child = take_buffer entry.end_ packed in
            children := (packed.origin - parent_start, child) :: !children;
            None
        | None ->
            let stop = pos cursor - entry.size in
            let node_type = types entry.id in
            next cursor;
            let group =
              if entry.id < min_repeat_type then None
              else
                Some
                  { boundary = []; end_ = entry.end_; look_ahead = !look_ahead }
            in
            Some
              {
                entry;
                position;
                stop;
                depth;
                node_type;
                end_look_ahead = !look_ahead;
                end_context = !context_hash;
                children = ref [];
                group;
              })
  in
  let finish_group frame group group_start =
    let start = frame.entry.start in
    (* The cursor walks backwards, so prepending produces source order.
       A shared list tail marks the groups already finished on the right. *)
    let rec collect acc children =
      if children == group.boundary then Array.of_list (List.rev acc)
      else
        match children with
        | (pos, child) :: rest ->
            collect ((pos + start - group_start, child) :: acc) rest
        | [] -> assert false
    in
    let children = collect [] !(frame.children) in
    let tree =
      make_tree frame.node_type children ~length:(group.end_ - group_start)
        ~look_ahead:(group.look_ahead - group.end_)
        ~context_hash:!context_hash
    in
    frame.children := (group_start - start, Tree.Node tree) :: group.boundary
  in
  let finish_tree frame =
    let entry = frame.entry in
    let length = entry.end_ - entry.start in
    match frame.group with
    | Some group when group.boundary <> [] ->
        if !(frame.children) != group.boundary then
          finish_group frame group entry.start;
        let make = make_balanced frame.node_type in
        balance_range
          (node_size frame.node_type)
          ~make_top:make ~make_inner:make
          (Array.of_list !(frame.children))
          ~length
    | _ ->
        make_tree frame.node_type
          (Array.of_list !(frame.children))
          ~length
          ~look_ahead:(frame.end_look_ahead - entry.end_)
          ~context_hash:frame.end_context
  in
  let root_children = ref [] in
  (* Pending trees form an explicit stack so Melange reaches the same
     depth cutoff as native OCaml and the upstream parser. *)
  let rec collect frames =
    match frames with
    | [] -> (
        if pos cursor > 0 then
          match
            take_node (current cursor) start buffer_start root_children None 0
          with
          | None -> collect []
          | Some frame -> collect [ frame ])
    | frame :: parents when pos cursor <= frame.stop ->
        let tree = finish_tree frame in
        let children =
          match parents with
          | [] -> root_children
          | parent :: _ -> parent.children
        in
        children := (frame.position, Tree.Node tree) :: !children;
        collect parents
    | frame :: _ -> (
        let entry = current cursor in
        let parent_start = frame.entry.start in
        match frame.group with
        | Some group when entry.id = frame.entry.id && entry.size >= 0 ->
            if entry.end_ <= group.end_ - max_buffer_length then (
              finish_group frame group entry.end_;
              group.boundary <- !(frame.children);
              group.end_ <- entry.end_;
              group.look_ahead <- !look_ahead);
            next cursor;
            collect frames
        | _ when frame.depth > depth_cutoff ->
            take_flat_node parent_start frame.stop frame.children;
            collect frames
        | Some group
          when record_kind entry.size = Reuse
               && Tree.node_type reused.(entry.id) == frame.node_type ->
            if !(frame.children) != group.boundary then
              finish_group frame group entry.end_;
            group.end_ <- entry.start;
            group.look_ahead <- !look_ahead;
            next cursor;
            frame.children :=
              (entry.start - parent_start, Tree.Node reused.(entry.id))
              :: !(frame.children);
            group.boundary <- !(frame.children);
            collect frames
        | group -> (
            let repeat_id = Option.map (fun _ -> frame.entry.id) group in
            match
              take_node entry parent_start frame.stop frame.children repeat_id
                (frame.depth + 1)
            with
            | None -> collect frames
            | Some child -> collect (child :: frames)))
  in
  collect [];
  let children = Array.of_list !root_children in
  let length =
    match length with
    | Some length -> length
    | None when Array.length children = 0 -> 0
    | None ->
        let position, child = children.(Array.length children - 1) in
        position + child_length child
  in
  Tree.make (types top_id) children ~length
