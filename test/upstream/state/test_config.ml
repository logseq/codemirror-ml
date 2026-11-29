open Codemirror_ml_state

let cases =
  [
    ( "Supplemental Config combines partial values in order and applies defaults last",
      fun () ->
        let merged =
          Config.field ~equal:String.equal ~combine:(fun left right -> left ^ "->" ^ right) "merged"
        in
        let strict = Config.field ~equal:Bool.equal "strict" in
        let missing = Config.field ~equal:Int.equal "missing" in
        let partial value = Config.set Config.empty merged value in
        let initial = Config.set (partial "a") strict true in
        let defaults = Config.set (partial "unused") missing 7 in
        let result = Config.combine_config ~defaults [ initial; initial; partial "b"; partial "c" ] in
        (match result with
        | Error _ -> failwith "Expected partial configurations to combine"
        | Ok config ->
            assert (Config.get config merged = Some "a->b->c");
            assert (Config.get config strict = Some true);
            assert (Config.get config missing = Some 7));
        let conflicting = Config.set Config.empty strict false in
        match Config.combine_config ~defaults [ initial; conflicting ] with
        | Error (Config.Conflict "strict") -> ()
        | _ -> failwith "Expected a conflict for the strict field" );
  ]
