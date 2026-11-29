let simple_case_fold = Unicode_data.simple_fold
let uppercase_ascii code = code >= 0x41 && code <= 0x5a
let lowercase_ascii code = code >= 0x61 && code <= 0x7a

let case_context code =
  if uppercase_ascii code || lowercase_ascii code then Unicode_data.Cased
  else Unicode_data.case_context code

let to_lowercase text =
  let length = Utf16.length text in
  let rec following_cased index =
    if index = length then false
    else
      let code = Packed_utf16.point_at text index in
      match case_context code with
      | Unicode_data.Cased -> true
      | Unicode_data.Ignorable ->
          following_cased (index + Utf16.code_point_size code)
      | Unicode_data.Other -> false
  in
  let output = ref None in
  let replace index code =
    let buffer =
      match !output with
      | Some buffer -> buffer
      | None ->
          let buffer = Buffer.create (length * 2) in
          Code_points.add_prefix buffer text ~length:index;
          output := Some buffer;
          buffer
    in
    Code_points.add buffer code
  in
  let rec loop index preceding_cased =
    if index < length then (
      let code = Packed_utf16.point_at text index in
      let next = index + Utf16.code_point_size code in
      (if uppercase_ascii code then replace index (code + 0x20)
       else if code = 0x03a3 && preceding_cased && not (following_cased next)
       then replace index 0x03c2
       else if code < 0x80 || not (Unicode_data.lowercase code (replace index))
       then
         match !output with
         | Some buffer -> Code_points.add buffer code
         | None -> ());
      let preceding_cased =
        match case_context code with
        | Unicode_data.Cased -> true
        | Unicode_data.Ignorable -> preceding_cased
        | Unicode_data.Other -> false
      in
      loop next preceding_cased)
  in
  loop 0 false;
  match !output with Some buffer -> Code_points.contents buffer | None -> text

let rec first_uppercase_change text length index =
  if index = length then length
  else
    let code = Packed_utf16.point_at text index in
    if
      lowercase_ascii code
      || (code >= 0x80 && Unicode_data.uppercase code ignore)
    then index
    else first_uppercase_change text length (index + Utf16.code_point_size code)

let to_uppercase text =
  let length = Utf16.length text in
  let first = first_uppercase_change text length 0 in
  if first = length then text
  else
    let buffer = Buffer.create (length * 2) in
    Code_points.add_prefix buffer text ~length:first;
    let add = Code_points.add buffer in
    let rec loop index =
      if index < length then (
        let code = Packed_utf16.point_at text index in
        if lowercase_ascii code then add (code - 0x20)
        else if code < 0x80 || not (Unicode_data.uppercase code add) then
          add code;
        loop (index + Utf16.code_point_size code))
    in
    loop first;
    Code_points.contents buffer
