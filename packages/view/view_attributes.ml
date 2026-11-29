(* Port of combineAttrs from CodeMirror View's attributes.ts, MIT. *)

module Names = Map.Make (String)

type t = (string * string) list

let combine ~base sources =
  let merge attributes source =
    List.fold_left
      (fun attributes (name, value) ->
        let value =
          match (name, Names.find_opt name attributes) with
          | "class", Some previous when previous <> "" -> previous ^ " " ^ value
          | "style", Some previous when previous <> "" -> previous ^ ";" ^ value
          | _ -> value
        in
        Names.add name value attributes)
      attributes source
  in
  Names.bindings (List.fold_left merge (merge Names.empty base) sources)
