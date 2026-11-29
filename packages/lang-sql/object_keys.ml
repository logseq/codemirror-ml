let index name =
  let length = String.length name in
  if
    length = 0 || length > 10
    || (length > 1 && name.[0] = '0')
    || (not (String.for_all (fun ch -> ch >= '0' && ch <= '9') name))
    || (length = 10 && String.compare name "4294967295" >= 0)
  then None
  else Some (length, name)

let in_property_order entries =
  let numbered, named =
    List.fold_left
      (fun (numbered, named) ((name, _) as entry) ->
        match index name with
        | Some index -> ((index, entry) :: numbered, named)
        | None -> (numbered, entry :: named))
      ([], []) entries
  in
  let numbered = List.sort (fun (a, _) (b, _) -> compare a b) numbered in
  List.rev_append (List.rev_map snd numbered) (List.rev named)
