(* The CSS cases are adapted from style-mod 4.1.5, test/test-style-mod.js.
   Copyright (C) 2018 by Marijn Haverbeke and others. See ../LICENSE. *)

open Style_mod

let css name value = (name, Value value)
let nested selector style = (selector, Rules style)
let rule selector style = (selector, Some style)

let compile ?finish spec =
  match create ?finish spec with
  | Ok style -> style
  | Error (Non_primitive_property name) ->
      failwith ("Unexpected nested property: " ^ name)

let check label expected actual = if expected <> actual then failwith label

let upstream_css () =
  let replace_a s = String.map (function 'a' -> 'u' | c -> c) s in
  let cases =
    [
      ( "renders objects to CSS text",
        None,
        [ rule "main" [ css "color" "red"; css "border" "1px solid green" ] ],
        [ "main {color: red; border: 1px solid green;}" ] );
      ( "handles multiple rules",
        None,
        [
          rule "one" [ css "color" "green" ]; rule "two" [ css "color" "blue" ];
        ],
        [ "one {color: green;}"; "two {color: blue;}" ] );
      ( "supports &-nesting",
        None,
        [
          rule "main"
            [
              css "color" "yellow"; nested "&:hover" [ css "fontWeight" "bold" ];
            ];
        ],
        [ "main:hover {font-weight: bold;}"; "main {color: yellow;}" ] );
      ( "can replace multiple & markers",
        None,
        [ rule "main" [ nested "p &, div &" [ css "color" "blue" ] ] ],
        [ "p main, div main {color: blue;}" ] );
      ( "supports media queries",
        None,
        [
          rule "@media screen and (min-width: 400px)"
            [
              nested "main"
                [
                  css "fontFamily" "\"URW Bookman\"";
                  css "MozBoxSizing" "border-box";
                ];
            ];
        ],
        [
          "@media screen and (min-width: 400px) {main {"
          ^ "font-family: \"URW Bookman\"; -moz-box-sizing: border-box;}}";
        ] );
      ( "can render keyframes",
        None,
        [
          rule "@keyframes foo"
            [
              nested "0%" [ css "color" "blue" ];
              nested "50%" [ css "color" "red" ];
            ];
        ],
        [ "@keyframes foo {0% {color: blue;} 50% {color: red;}}" ] );
      ( "doesn't mangle keyframe names",
        Some (fun s -> ".foo " ^ s),
        [
          rule "@keyframes foo"
            [
              nested "0%" [ css "color" "blue" ];
              nested "50%" [ css "color" "red" ];
            ];
        ],
        [ "@keyframes foo {0% {color: blue;} 50% {color: red;}}" ] );
      ( "can render multiple instances of a property",
        None,
        [
          rule "main"
            [ css "color" "rgba(100, 100, 100, .5)"; css "color_2" "grey" ];
        ],
        [ "main {color: rgba(100, 100, 100, .5); color: grey;}" ] );
      ( "can expand multiple selectors at once",
        None,
        [ rule "one, two" [ nested "&.x" [ css "color" "yellow" ] ] ],
        [ "one.x, two.x {color: yellow;}" ] );
      ( "allows processing of selectors",
        Some replace_a,
        [
          rule "abc, cba" [ css "color" "yellow" ];
          rule "@media stuff" [ nested "abc" [ css "fontWeight" "bold" ] ];
        ],
        [
          "ubc, cbu {color: yellow;}"; "@media stuff {ubc {font-weight: bold;}}";
        ] );
      ( "doesn't split on commas in brackets",
        None,
        [ rule "div:has(strong), a" [ nested "&.x" [ css "color" "yellow" ] ] ],
        [ "div:has(strong).x, a.x {color: yellow;}" ] );
      ( "doesn't split on commas in literals",
        None,
        [
          rule "div[foo='one, two'], a"
            [ nested "&.x" [ css "color" "yellow" ] ];
        ],
        [ "div[foo='one, two'].x, a.x {color: yellow;}" ] );
      ( "doesn't de-camel-case variable names",
        None,
        [ rule "div" [ css "--fooBar" "#fff"; css "--baz_bug" "#000" ] ],
        [ "div {--fooBar: #fff; --baz_bug: #000;}" ] );
    ]
  in
  List.iter
    (fun (label, finish, spec, expected) ->
      let expected = String.concat "\n" expected in
      let actual = get_rules (compile ?finish spec) in
      if expected <> actual then
        failwith
          (Printf.sprintf "%s: expected %S, got %S" label expected actual))
    cases

let registry_mount () =
  let module R = Registry in
  let first = compile [ rule "p" [ css "color" "red" ] ] in
  let second = compile [ rule "p" [ css "color" "blue" ] ] in
  let distinct_first = compile [ rule "p" [ css "color" "red" ] ] in
  let registry = R.create () in
  let mount ?nonce styles expected_text expected_nonce =
    let { R.css_text; nonce } = R.mount registry ?nonce styles in
    check "mount text" expected_text css_text;
    check "mount nonce" expected_nonce nonce
  in
  mount ~nonce:"initial"
    [ first; second; distinct_first ]
    (Some "p {color: red;}\np {color: blue;}\np {color: red;}\n")
    (Some "initial");
  mount ~nonce:"initial" [ second ] None None;
  mount ~nonce:"" [ second; first ]
    (Some "p {color: blue;}\np {color: red;}\np {color: red;}\n") None;
  mount ~nonce:"next" [] None (Some "next")

let () =
  upstream_css ();
  registry_mount ()
