(* Ported from @codemirror/state 6.7.6 (test/test-state.ts).
   Copyright (C) 2018-2021 by Marijn Haverbeke <marijn@haverbeke.berlin> and others

   Permission is hereby granted, free of charge, to any person obtaining a copy
   of this software and associated documentation files (the "Software"), to deal
   in the Software without restriction, including without limitation the rights
   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
   copies of the Software, and to permit persons to whom the Software is
   furnished to do so, subject to the following conditions:

   The above copyright notice and this permission notice shall be included in
   all copies or substantial portions of the Software.

   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
   THE SOFTWARE. *)

open Codemirror_ml_state

let utf16 = Utf16.of_utf8
let insert text = Change_set.String (utf16 text)
let doc_string state = Utf16.to_utf8 (Text.to_string (Editor_state.doc state))
let state_with_doc doc = Editor_state.create ~doc:(insert doc) ()
let selection state = Editor_state.selection state
let main state = Editor_selection.main (selection state)
let update state spec = Editor_state.update state [ spec ]
let apply state spec = Transaction.state (update state spec)
let noop state = apply state (Transaction.spec ())

let reconfigure state extension =
  apply state
    (Transaction.spec
       ~effects:[ State_effect.of_ State_effect.reconfigure extension ]
       ())

let edit ?to_ ?text from =
  Change_set.Edit { from; to_; insert = Option.map insert text }

let contains str part =
  let length = String.length part in
  let rec find pos =
    pos + length <= String.length str
    && (String.equal (String.sub str pos length) part || find (pos + 1))
  in
  find 0

let assert_throws ?message f =
  match f () with
  | exception Invalid_argument reason ->
      Option.iter
        (fun expected ->
          if not (contains (String.lowercase_ascii reason) expected) then
            failwith ("Unexpected error: " ^ reason))
        message
  | _ -> failwith "Expected Invalid_argument"

let counter () =
  State_field.define ~create:(fun _ -> 0) ~update:(fun count _ -> count + 1) ()

type json_field = { n : int }

let some_annotation = Annotation.define ()

let cases : (string * (unit -> unit)) list =
  [
    ( "EditorState holds doc and selection properties",
      fun () ->
        let state = state_with_doc "hello" in
        assert (String.equal (doc_string state) "hello");
        assert (Selection_range.from (main state) = 0) );
    ( "EditorState can apply changes",
      fun () ->
        let state = state_with_doc "hello" in
        let changes =
          Change_set.Specs [ edit ~to_:4 ~text:"w" 2; edit ~text:"!" 5 ]
        in
        let transaction = update state (Transaction.spec ~changes ()) in
        assert (
          String.equal (doc_string (Transaction.state transaction)) "hewo!") );
    ( "EditorState maps selection through changes",
      fun () ->
        let selection =
          Editor_selection.create
            (List.map (fun pos -> Selection_range.cursor pos) [ 0; 4; 8 ])
        in
        let extensions =
          Facet.of_ Editor_state.allow_multiple_selections true
        in
        let state =
          Editor_state.create ~doc:(insert "abcdefgh") ~extensions ~selection ()
        in
        let state =
          apply state (Editor_state.replace_selection state (insert "Q"))
        in
        assert (String.equal (doc_string state) "QabcdQefghQ");
        let positions =
          List.map Selection_range.from
            (Editor_selection.ranges (Editor_state.selection state))
        in
        assert (positions = [ 1; 6; 11 ]) );
    ( "EditorState can store annotations on transactions",
      fun () ->
        let tr =
          update (state_with_doc "foo")
            (Transaction.spec
               ~annotations:[ Annotation.of_ some_annotation 55 ]
               ())
        in
        assert (Transaction.annotation tr some_annotation = Some 55) );
    ( "EditorState throws when a change's bounds are invalid",
      fun () ->
        let state = state_with_doc "1234" in
        let check changes =
          assert_throws (fun () -> update state (Transaction.spec ~changes ()))
        in
        check (edit ~to_:1 (-1));
        check (edit ~to_:1 2);
        check (edit ~to_:10 ~text:"x" 2) );
    ( "EditorState stores and updates tab size",
      fun () ->
        let default = Editor_state.create () in
        let two =
          Editor_state.create
            ~extensions:(Facet.of_ Editor_state.tab_size_facet 2)
            ()
        in
        assert (Editor_state.tab_size default = 4);
        assert (Editor_state.tab_size two = 2);
        let updated =
          reconfigure default (Facet.of_ Editor_state.tab_size_facet 8)
        in
        assert (Editor_state.tab_size updated = 8) );
    ( "EditorState stores and updates the line separator",
      fun () ->
        let default = Editor_state.create () in
        let separator = Editor_state.line_separator in
        let crlf =
          Editor_state.create
            ~extensions:(Facet.of_ separator (utf16 "\r\n"))
            ()
        in
        let sample = utf16 "a\nb" in
        let check_separator state expected =
          match Editor_state.facet state separator with
          | Some value -> assert (Utf16.equal value (utf16 expected))
          | None -> failwith "Expected a configured line separator"
        in
        assert (Option.is_none (Editor_state.facet default separator));
        assert (Text.lines (Editor_state.to_text default sample) = 2);
        check_separator crlf "\r\n";
        assert (Text.lines (Editor_state.to_text crlf sample) = 1);
        let updated = reconfigure crlf (Facet.of_ separator (utf16 "\n")) in
        check_separator updated "\n" );
    ( "EditorState stores and updates fields",
      fun () ->
        let first = counter () in
        let second =
          State_field.define
            ~create:(fun state -> Editor_state.field state first + 10)
            ~update:(fun value _ -> value)
            ()
        in
        let extensions =
          Extension.group
            [ State_field.extension first; State_field.extension second ]
        in
        let state = Editor_state.create ~extensions () in
        assert (Editor_state.field state first = 0);
        assert (Editor_state.field state second = 10);
        let state = noop state in
        assert (Editor_state.field state first = 1);
        assert (Editor_state.field state second = 10) );
    ( "EditorState allows fields to have an initializer",
      fun () ->
        let field = counter () in
        let state =
          Editor_state.create
            ~extensions:(State_field.init field (fun _ -> 10))
            ()
        in
        assert (Editor_state.field state field = 10);
        assert (Editor_state.field (noop state) field = 11) );
    ( "EditorState can be serialized to JSON",
      fun () ->
        let field =
          State_field.define
            ~create:(fun _ -> { n = 0 })
            ~update:(fun { n } _ -> { n = n + 1 })
            ~to_json:(fun { n } _ -> Json.Object [ ("number", Json.Int n) ])
            ~from_json:(fun json _ ->
              match json with
              | Json.Object [ ("number", Json.Int n) ] -> { n }
              | _ -> failwith "Expected field JSON with a number")
            ()
        in
        let fields = [ ("f", State_field.Field field) ] in
        let state =
          noop
            (Editor_state.create ~extensions:(State_field.extension field) ())
        in
        let json = Editor_state.to_json ~fields state in
        (match json with
        | Json.Object properties ->
            assert (
              List.assoc "f" properties = Json.Object [ ("number", Json.Int 1) ])
        | _ -> failwith "Expected editor state JSON object");
        let restored = Editor_state.from_json ~fields json in
        assert (Editor_state.field restored field = { n = 1 }) );
    ( "EditorState can preserve fields across reconfiguration",
      fun () ->
        let field = counter () in
        let extension = State_field.extension field in
        let start =
          noop
            (Editor_state.create ~extensions:(Extension.group [ extension ]) ())
        in
        assert (Editor_state.field start field = 1);
        assert (Editor_state.field (reconfigure start extension) field = 2);
        assert (
          Option.is_none
            (Editor_state.field_opt (reconfigure start Extension.empty) field))
    );
    ( "EditorState can replace extension groups",
      fun () ->
        let comp = Compartment.create () and facet = Facet.define_list () in
        let content = Facet.of_ facet 10 in
        let state =
          Editor_state.create
            ~extensions:
              (Extension.group
                 [ Compartment.of_ comp content; Facet.of_ facet 20 ])
            ()
        in
        let check_content state expected =
          match Compartment.get comp state with
          | Some content -> assert (Extension.equal content expected)
          | None -> failwith "Expected active compartment"
        in
        let replace state content =
          apply state
            (Transaction.spec
               ~effects:[ Compartment.reconfigure comp content ]
               ())
        in
        check_content state content;
        assert (Editor_state.facet state facet = [ 10; 20 ]);
        let content2 =
          Extension.group [ Facet.of_ facet 1; Facet.of_ facet 2 ]
        in
        let state2 = replace state content2 in
        check_content state2 content2;
        assert (Editor_state.facet state2 facet = [ 1; 2; 20 ]);
        let state3 = replace state2 (Facet.of_ facet 3) in
        assert (Editor_state.facet state3 facet = [ 3; 20 ]) );
    ( "EditorState raises an error on duplicate extension groups",
      fun () ->
        let comp = Compartment.create () and facet = Facet.define_list () in
        let one = Compartment.of_ comp (Facet.of_ facet 1) in
        let two = Compartment.of_ comp (Facet.of_ facet 2) in
        let check extensions =
          assert_throws ~message:"duplicate use of compartment" (fun () ->
              Editor_state.create ~extensions ())
        in
        check (Extension.group [ one; two ]);
        check (Compartment.of_ comp (Compartment.of_ comp (Facet.of_ facet 1)))
    );
    ( "EditorState preserves compartments on reconfigure",
      fun () ->
        let comp = Compartment.create () and facet = Facet.define_list () in
        let initial = Compartment.of_ comp (Facet.of_ facet 10) in
        let state =
          Editor_state.create
            ~extensions:(Extension.group [ initial; Facet.of_ facet 20 ])
            ()
        in
        let state =
          apply state
            (Transaction.spec
               ~effects:[ Compartment.reconfigure comp (Facet.of_ facet 0) ]
               ())
        in
        assert (Editor_state.facet state facet = [ 0; 20 ]);
        let state =
          reconfigure state (Extension.group [ initial; Facet.of_ facet 2 ])
        in
        assert (Editor_state.facet state facet = [ 0; 2 ]) );
    ( "EditorState forgets dropped compartments",
      fun () ->
        let comp = Compartment.create () and facet = Facet.define_list () in
        let initial = Compartment.of_ comp (Facet.of_ facet 10) in
        let state =
          Editor_state.create
            ~extensions:(Extension.group [ initial; Facet.of_ facet 20 ])
            ()
        in
        let state =
          apply state
            (Transaction.spec
               ~effects:[ Compartment.reconfigure comp (Facet.of_ facet 0) ]
               ())
        in
        assert (Editor_state.facet state facet = [ 0; 20 ]);
        let state = reconfigure state (Facet.of_ facet 2) in
        assert (Editor_state.facet state facet = [ 2 ]);
        assert (Option.is_none (Compartment.get comp state));
        let state =
          reconfigure state (Extension.group [ initial; Facet.of_ facet 2 ])
        in
        assert (Editor_state.facet state facet = [ 10; 2 ]) );
    ( "EditorState allows facets computed from fields",
      fun () ->
        let field =
          State_field.define
            ~create:(fun _ -> [ 0 ])
            ~update:(fun value tr ->
              if Transaction.doc_changed tr then
                [ Text.length (Editor_state.doc (Transaction.state tr)) ]
              else value)
            ()
        in
        let facet = Facet.define_list () in
        let computed =
          Facet.compute facet
            [ State_field.dependency field ]
            (fun state ->
              match Editor_state.field state field with
              | value :: _ -> value
              | [] -> failwith "Expected a nonempty state field")
        in
        let state =
          Editor_state.create
            ~extensions:
              (Extension.group
                 [ State_field.extension field; computed; Facet.of_ facet 1 ])
            ()
        in
        assert (Editor_state.facet state facet = [ 0; 1 ]);
        assert (
          Editor_state.facet (noop state) facet
          == Editor_state.facet state facet);
        let state3 =
          apply state (Transaction.spec ~changes:(edit ~text:"hi" 0) ())
        in
        assert (Editor_state.facet state3 facet = [ 2; 1 ]) );
    ( "EditorState blocks multiple selections when not allowed",
      fun () ->
        let cursors =
          Editor_selection.create
            [ Selection_range.cursor 0; Selection_range.cursor 1 ]
        in
        let state =
          Editor_state.create ~selection:cursors ~doc:(insert "123") ()
        in
        assert (List.length (Editor_selection.ranges (selection state)) = 1);
        let updated = apply state (Transaction.spec ~selection:cursors ()) in
        assert (List.length (Editor_selection.ranges (selection updated)) = 1)
    );
    ( "EditorState changeByRange can make simple changes",
      fun () ->
        let state = state_with_doc "hi" in
        let spec =
          Editor_state.change_by_range state (fun range ->
              let from = Selection_range.from range in
              {
                range = Selection_range.cursor (from + 1);
                changes = Some (edit ~to_:(from + 1) ~text:"q" from);
                effects = [];
              })
        in
        let state = apply state spec in
        assert (String.equal (doc_string state) "qi");
        assert (Selection_range.from (main state) = 1) );
    ( "EditorState changeByRange does the right thing when there are multiple \
       selections",
      fun () ->
        let ranges =
          List.map
            (fun from -> Selection_range.range ~anchor:from (from + 1))
            [ 0; 2; 4; 6 ]
        in
        let extensions =
          Facet.of_ Editor_state.allow_multiple_selections true
        in
        let state =
          Editor_state.create ~doc:(insert "1 2 3 4")
            ~selection:(Editor_selection.create ranges)
            ~extensions ()
        in
        let spec =
          Editor_state.change_by_range state (fun range ->
              let from = Selection_range.from range in
              let count = (from lsr 1) + 1 in
              {
                range = Selection_range.range ~anchor:from (from + count);
                changes =
                  Some
                    (edit
                       ~to_:(Selection_range.to_ range)
                       ~text:(String.make count '-') from);
                effects = [];
              })
        in
        let state = apply state spec in
        assert (String.equal (doc_string state) "- -- --- ----");
        let positions =
          List.map
            (fun range ->
              (Selection_range.from range, Selection_range.to_ range))
            (Editor_selection.ranges (selection state))
        in
        assert (positions = [ (0, 1); (2, 4); (5, 8); (9, 13) ]) );
    ( "EditorState changeFilter can cancel changes",
      fun () ->
        let extensions =
          Facet.of_ Editor_state.change_filter (fun tr ->
              let changes = Transaction.changes tr in
              if Change_set.new_length changes <= Change_set.length changes then
                Editor_state.Allow
              else Editor_state.Cancel)
        in
        let state =
          Editor_state.create ~extensions ~doc:(insert "one two") ()
        in
        let first =
          apply state
            (Transaction.spec ~changes:(edit ~text:" three" 3)
               ~selection:(Editor_selection.single 13)
               ())
        in
        assert (String.equal (doc_string first) "one two");
        assert (Selection_range.head (main first) = 7);
        let second =
          apply state (Transaction.spec ~changes:(edit ~to_:7 ~text:"2" 4) ())
        in
        assert (String.equal (doc_string second) "one 2") );
    ( "EditorState changeFilter can split changes",
      fun () ->
        let extensions =
          Facet.of_ Editor_state.change_filter (fun tr ->
              let length =
                Text.length (Editor_state.doc (Transaction.start_state tr))
              in
              Editor_state.Protect [ (length / 3, 2 * length / 3) ])
        in
        let state = Editor_state.create ~extensions ~doc:(insert "onetwo") () in
        let state =
          apply state (Transaction.spec ~changes:(edit ~to_:6 0) ())
        in
        assert (String.equal (doc_string state) "et") );
    ( "EditorState changeFilter combines filter masks",
      fun () ->
        let protect from to_ =
          Facet.of_ Editor_state.change_filter (fun _ ->
              Editor_state.Protect [ (from, to_) ])
        in
        let extensions = Extension.group [ protect 0 2; protect 4 6 ] in
        let state = Editor_state.create ~extensions ~doc:(insert "onetwo") () in
        let state =
          apply state (Transaction.spec ~changes:(edit ~to_:6 0) ())
        in
        assert (String.equal (doc_string state) "onwo") );
    ( "EditorState changeFilter can be turned off",
      fun () ->
        let extensions =
          Facet.of_ Editor_state.change_filter (fun _ -> Editor_state.Cancel)
        in
        let state = Editor_state.create ~extensions () in
        let changes = edit ~text:"hi" 0 in
        let length ?filter () =
          Text.length
            (Editor_state.doc
               (apply state (Transaction.spec ~changes ?filter ())))
        in
        assert (length () = 0);
        assert (length ~filter:false () = 2) );
    ( "EditorState transactionFilter can constrain the selection",
      fun () ->
        let filtered =
          Facet.of_ Editor_state.transaction_filter (fun tr ->
              match Transaction.selection tr with
              | Some selection
                when Selection_range.to_ (Editor_selection.main selection) > 4
                ->
                  let spec =
                    Transaction.spec ~selection:(Editor_selection.single 4) ()
                  in
                  Editor_state.Specs [ Transaction.as_spec tr; spec ]
              | _ -> Editor_state.Transaction tr)
        in
        let state =
          Editor_state.create ~doc:(insert "one two") ~extensions:filtered ()
        in
        let result_to pos =
          let tr =
            update state
              (Transaction.spec ~selection:(Editor_selection.single pos) ())
          in
          match Transaction.selection tr with
          | Some selection ->
              Selection_range.to_ (Editor_selection.main selection)
          | None -> failwith "Expected explicit transaction selection"
        in
        assert (result_to 3 = 3);
        assert (result_to 7 = 4) );
    ( "EditorState transactionFilter can append sequential changes",
      fun () ->
        let filtered =
          Facet.of_ Editor_state.transaction_filter (fun tr ->
              let at = Change_set.new_length (Transaction.changes tr) in
              let spec =
                Transaction.spec ~changes:(edit ~text:"!" at) ~sequential:true
                  ()
              in
              Editor_state.Specs [ Transaction.as_spec tr; spec ])
        in
        let state =
          Editor_state.create ~doc:(insert "one two") ~extensions:filtered ()
        in
        let state =
          apply state (Transaction.spec ~changes:(edit ~text:"," 3) ())
        in
        assert (String.equal (doc_string state) "one, two!") );
    ( "EditorState transactionExtender can add annotations",
      fun () ->
        let annotation = Annotation.define () in
        let extensions =
          Facet.of_ Editor_state.transaction_extender (fun _ ->
              Some
                {
                  added_annotations = [ Annotation.of_ annotation 100 ];
                  added_effects = [];
                })
        in
        let state = Editor_state.create ~extensions () in
        let changes = edit ~text:"!" 0 in
        let tr = update state (Transaction.spec ~changes ()) in
        assert (Transaction.annotation tr annotation = Some 100);
        let unfiltered =
          update state (Transaction.spec ~changes ~filter:false ())
        in
        assert (Transaction.annotation unfiltered annotation = Some 100) );
    ( "EditorState transactionExtender allows multipe extenders to take effect",
      fun () ->
        let effect_key = State_effect.define () in
        let extender value =
          Facet.of_ Editor_state.transaction_extender (fun _ ->
              Some
                {
                  added_effects = [ State_effect.of_ effect_key value ];
                  added_annotations = [];
                })
        in
        let state =
          Editor_state.create
            ~extensions:(Extension.group [ extender 1; extender 2 ])
            ()
        in
        let tr = update state (Transaction.spec ~scroll_into_view:true ()) in
        let values =
          List.map
            (fun item ->
              Option.value (State_effect.get effect_key item) ~default:0)
            (Transaction.effects tr)
        in
        assert (values = [ 2; 1 ]) );
  ]
