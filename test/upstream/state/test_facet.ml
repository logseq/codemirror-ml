(* Adapted from CodeMirror State 6.7.6 (test/test-facet.ts), MIT licensed.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. *)

open Codemirror_ml_state

let mk extensions =
  Editor_state.create ~extensions:(Extension.group extensions) ()

let num : (int, int list) Facet.t = Facet.define_list ()
let str = Facet.define_list ~compare_input:String.equal ()
let bool : (bool, bool list) Facet.t = Facet.define_list ()

let apply ?changes ?selection ?effects state =
  Editor_state.update state [ Transaction.spec ?changes ?selection ?effects () ]
  |> Transaction.state

let append state extension =
  apply ~effects:[ State_effect.of_ State_effect.append_config extension ] state

let reconfigure state extensions =
  apply
    ~effects:
      [ State_effect.of_ State_effect.reconfigure (Extension.group extensions) ]
    state

let insert_hello state =
  let insert = Some (Change_set.String (Utf16.of_utf8 "hello")) in
  apply ~changes:(Change_set.Edit { from = 0; to_ = None; insert }) state

let doc_length state = Text.length (Editor_state.doc state)
let join_str = String.concat ","
let join_int values = join_str (List.map string_of_int values)

let string_contains text pattern =
  let width = String.length pattern in
  let rec search i =
    i + width <= String.length text
    && (String.sub text i width = pattern || search (i + 1))
  in
  search 0

let cases : (string * (unit -> unit)) list =
  [
    ( "EditorState facets allows querying of facets",
      fun () ->
        let state =
          mk
            [
              Facet.of_ num 10;
              Facet.of_ num 20;
              Facet.of_ str "x";
              Facet.of_ str "y";
            ]
        in
        assert (Editor_state.facet state num = [ 10; 20 ]);
        assert (Editor_state.facet state str = [ "x"; "y" ]) );
    ( "EditorState facets includes sub-extenders",
      fun () ->
        let e s =
          Extension.group
            [ Facet.of_ num (String.length s); Facet.of_ num (int_of_string s) ]
        in
        let state = mk [ Facet.of_ num 5; e "20"; Facet.of_ num 40; e "100" ] in
        assert (Editor_state.facet state num = [ 5; 2; 20; 40; 3; 100 ]) );
    ( "EditorState facets only includes duplicated extensions once",
      fun () ->
        let e = Facet.of_ num 50 in
        let state = mk [ Facet.of_ num 1; e; Facet.of_ num 4; e ] in
        assert (Editor_state.facet state num = [ 1; 50; 4 ]) );
    ( "EditorState facets returns an empty array for absent facet",
      fun () -> assert (Editor_state.facet (mk []) num = []) );
    ( "EditorState facets sorts extensions by priority",
      fun () ->
        let state =
          mk
            [
              Facet.of_ str "a";
              Facet.of_ str "b";
              Precedence.high (Facet.of_ str "c");
              Precedence.highest (Facet.of_ str "d");
              Precedence.low (Facet.of_ str "e");
              Precedence.high (Facet.of_ str "f");
              Facet.of_ str "g";
            ]
        in
        assert (
          Editor_state.facet state str = [ "d"; "c"; "f"; "a"; "b"; "g"; "e" ])
    );
    ( "EditorState facets lets sub-extensions inherit their parent's priority",
      fun () ->
        let e n = Facet.of_ num n in
        let state = mk [ Facet.of_ num 1; Precedence.highest (e 2); e 4 ] in
        assert (Editor_state.facet state num = [ 2; 1; 4 ]) );
    ( "EditorState facets supports dynamic facet",
      fun () ->
        let state =
          mk [ Facet.of_ num 1; Facet.compute num [] (fun _ -> 88) ]
        in
        assert (Editor_state.facet state num = [ 1; 88 ]) );
    ( "EditorState facets only recomputes a facet value when necessary",
      fun () ->
        let state =
          mk
            [
              Facet.of_ num 1;
              Facet.compute num
                [ Facet.dependency str ]
                (fun state ->
                  String.length (join_str (Editor_state.facet state str)));
              Facet.of_ str "hello";
            ]
        in
        let values = Editor_state.facet state num in
        assert (values = [ 1; 5 ]);
        assert (Editor_state.facet (apply state) num == values) );
    ( "EditorState facets can handle dependencies on facets that aren't \
       present in the state",
      fun () ->
        let state =
          mk
            [
              Facet.compute num
                [ Facet.dependency str ]
                (fun state ->
                  String.length (join_str (Editor_state.facet state str)));
              Facet.compute str
                [ Facet.dependency bool ]
                (fun state ->
                  join_str
                    (List.map string_of_bool (Editor_state.facet state bool)));
            ]
        in
        assert (Editor_state.facet (apply state) num = [ 0 ]) );
    ( "EditorState facets can specify a dependency on the document",
      fun () ->
        let count = ref 0 in
        let state =
          mk
            [
              Facet.compute num [ Facet.doc ] (fun _ ->
                  let value = !count in
                  incr count;
                  value);
            ]
        in
        assert (Editor_state.facet state num = [ 0 ]);
        let state = insert_hello state in
        assert (Editor_state.facet state num = [ 1 ]);
        let state = apply state in
        assert (Editor_state.facet state num = [ 1 ]) );
    ( "EditorState facets can specify a dependency on the selection",
      fun () ->
        let count = ref 0 in
        let state =
          mk
            [
              Facet.compute num [ Facet.selection ] (fun _ ->
                  let value = !count in
                  incr count;
                  value);
            ]
        in
        assert (Editor_state.facet state num = [ 0 ]);
        let state = insert_hello state in
        assert (Editor_state.facet state num = [ 1 ]);
        let state = apply ~selection:(Editor_selection.single 2) state in
        assert (Editor_state.facet state num = [ 2 ]);
        let state = apply state in
        assert (Editor_state.facet state num = [ 2 ]) );
    ( "EditorState facets can provide multiple values at once",
      fun () ->
        let state =
          mk
            [
              Facet.compute_n num [ Facet.doc ] (fun state ->
                  if doc_length state mod 2 = 1 then [ 100; 10 ] else []);
              Facet.of_ num 1;
            ]
        in
        assert (Editor_state.facet state num = [ 1 ]);
        let state = insert_hello state in
        assert (Editor_state.facet state num = [ 100; 10; 1 ]) );
    ( "EditorState facets works with a static combined facet",
      fun () ->
        let f = Facet.define ~combine:(List.fold_left ( + ) 0) () in
        let state = mk [ Facet.of_ f 1; Facet.of_ f 2; Facet.of_ f 3 ] in
        assert (Editor_state.facet state f = 6) );
    ( "EditorState facets works with a dynamic combined facet",
      fun () ->
        let f = Facet.define ~combine:(List.fold_left ( + ) 0) () in
        let state =
          mk
            [
              Facet.of_ f 1;
              Facet.compute f [ Facet.doc ] doc_length;
              Facet.of_ f 3;
            ]
        in
        assert (Editor_state.facet state f = 4);
        let state = insert_hello state in
        assert (Editor_state.facet state f = 9) );
    ( "EditorState facets survives reconfiguration",
      fun () ->
        let state =
          mk
            [
              Facet.compute num [ Facet.doc ] doc_length;
              Facet.of_ num 2;
              Facet.of_ str "3";
            ]
        in
        let updated =
          reconfigure state
            [ Facet.compute num [ Facet.doc ] doc_length; Facet.of_ num 2 ]
        in
        assert (Editor_state.facet state num == Editor_state.facet updated num);
        assert (List.length (Editor_state.facet updated str) = 0) );
    ( "EditorState facets survives unrelated reconfiguration even without \
       deep-compare",
      fun () ->
        let f =
          Facet.define ~combine:(fun values -> ref (List.length values)) ()
        in
        let state =
          mk [ Facet.compute f [ Facet.doc ] doc_length; Facet.of_ f 2 ]
        in
        let updated = append state (Facet.of_ str "hi") in
        assert (Editor_state.facet state f == Editor_state.facet updated f) );
    ( "EditorState facets preserves static facets across reconfiguration",
      fun () ->
        let state =
          mk [ Facet.of_ num 1; Facet.of_ num 2; Facet.of_ str "3" ]
        in
        let updated = reconfigure state [ Facet.of_ num 1; Facet.of_ num 2 ] in
        assert (Editor_state.facet state num == Editor_state.facet updated num)
    );
    ( "EditorState facets creates newly added fields when reconfiguring",
      fun () ->
        let state = mk [ Facet.of_ num 2 ] in
        let events = ref [] in
        let field =
          State_field.define
            ~create:(fun _ ->
              events := "create" :: !events;
              0)
            ~update:(fun value _ ->
              events := ("update " ^ string_of_int value) :: !events;
              value + 1)
            ()
        in
        let state = append state (State_field.extension field) in
        assert (String.concat ", " (List.rev !events) = "create, update 0");
        assert (Editor_state.field state field = 1) );
    ( "EditorState facets applies effects from reconfiguring transaction to \
       new fields",
      fun () ->
        let state = mk [] in
        let amount_effect = State_effect.define () in
        let field =
          State_field.define
            ~create:(fun state ->
              match Editor_state.facet state num with
              | [] -> 0
              | first :: _ -> first)
            ~update:(fun value tr ->
              List.fold_left
                (fun value e ->
                  match State_effect.get amount_effect e with
                  | None -> value
                  | Some amount -> value + amount)
                value (Transaction.effects tr))
            ()
        in
        let extensions =
          Extension.group [ State_field.extension field; Facet.of_ num 10 ]
        in
        let state =
          apply
            ~effects:
              [
                State_effect.of_ State_effect.append_config extensions;
                State_effect.of_ amount_effect 5;
              ]
            state
        in
        assert (Editor_state.field state field = 15) );
    ( "EditorState facets errors on cyclic dependencies",
      fun () ->
        match
          mk
            [
              Facet.compute num
                [ Facet.dependency str ]
                (fun state -> List.length (Editor_state.facet state str));
              Facet.compute str
                [ Facet.dependency num ]
                (fun state -> join_int (Editor_state.facet state num));
            ]
        with
        | _ -> failwith "Expected cyclic facet dependencies to raise"
        | exception exn ->
            assert (
              string_contains
                (String.lowercase_ascii (Printexc.to_string exn))
                "cyclic") );
    ( "EditorState facets updates facets computed from static values on \
       reconfigure",
      fun () ->
        let state =
          mk
            [
              Facet.compute num
                [ Facet.dependency str ]
                (fun state -> List.length (Editor_state.facet state str));
              Facet.of_ str "A";
            ]
        in
        let state = append state (Facet.of_ str "B") in
        assert (Editor_state.facet state num = [ 2 ]);
        let updated = append state (Facet.of_ bool false) in
        assert (Editor_state.facet state num == Editor_state.facet updated num)
    );
    ( "EditorState facets preserves dynamic facet values when dependencies \
       stay the same",
      fun () ->
        let f = Facet.define_list () in
        let state =
          mk [ Facet.compute f [] (fun _ -> ref 1); Facet.of_ str "A" ]
        in
        let updated = append state (Facet.of_ bool true) in
        assert (Editor_state.facet state f == Editor_state.facet updated f) );
  ]
