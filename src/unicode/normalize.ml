let decompose code emit =
  (* Unicode Standard Annex #15 specifies algorithmic Hangul decomposition. *)
  let s_index = code - 0xac00 in
  if s_index >= 0 && s_index < 11172 then (
    emit (0x1100 + (s_index / 588));
    emit (0x1161 + (s_index mod 588 / 28));
    let trailing = s_index mod 28 in
    if trailing <> 0 then emit (0x11a7 + trailing))
  else if code < 0xa0 || not (Unicode_data.decompose code emit) then emit code

let nfkd text =
  let length = Utf16.length text in
  let rec first_non_ascii index =
    if index = length || Utf16.get text index >= 0x80 then index
    else first_non_ascii (index + 1)
  in
  let start = first_non_ascii 0 in
  if start = length then text
  else
    let output = Buffer.create (length * 2) in
    Code_points.add_prefix output text ~length:start;
    let combining = ref [] in
    let flush_combining () =
      match !combining with
      | [] -> ()
      | items ->
          let in_order =
            List.stable_sort
              (fun (class_a, _) (class_b, _) -> Int.compare class_a class_b)
              (List.rev items)
          in
          List.iter (fun (_, code) -> Code_points.add output code) in_order;
          combining := []
    in
    let emit code =
      let ccc = if code < 0x300 then 0 else Unicode_data.combining_class code in
      if ccc <> 0 then combining := (ccc, code) :: !combining
      else (
        flush_combining ();
        Code_points.add output code)
    in
    let rec loop index =
      if index < length then (
        let code = Packed_utf16.point_at text index in
        decompose code emit;
        loop (index + Utf16.code_point_size code))
    in
    loop start;
    flush_combining ();
    Code_points.contents output
