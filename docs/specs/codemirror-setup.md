# CodeMirror editor presets

The reference is the `codemirror` npm package, version 6.0.2, at
[`76462c05acb10fe77e0f04edd7fcddfeb9987abd`](https://github.com/codemirror/basic-setup/blob/76462c05acb10fe77e0f04edd7fcddfeb9987abd/src/codemirror.ts).
The public OCaml package is `codemirror-ml.codemirror`, with the implementation
and interface under `packages/codemirror`. The module
`Codemirror_ml_codemirror` exports `basic_setup` and `minimal_setup` as
`Codemirror_ml_state.Extension.t` values and aliases
`Codemirror_ml_view.Editor_view` as `Editor_view`.
An executable selects the same regexp implementation used by the standalone
autocomplete and search libraries. Use `codemirror-ml.regexp.native` for native
and `codemirror-ml.regexp.melange` for Melange.

## Composition

The lists below specify the registration order at default precedence.
Constituent extensions retain their own precedence.

| Order | Basic setup | Minimal setup |
| ---: | --- | --- |
| 1 | Line numbers | Special character highlighting |
| 2 | Active line gutter highlighting | History |
| 3 | Special character highlighting | Draw selection |
| 4 | History | Fallback default syntax highlighting |
| 5 | Fold gutter | Keymap |
| 6 | Draw selection | |
| 7 | Drop cursor | |
| 8 | Allow multiple selections | |
| 9 | Indent on input | |
| 10 | Fallback default syntax highlighting | |
| 11 | Bracket matching | |
| 12 | Close brackets | |
| 13 | Autocompletion | |
| 14 | Rectangular selection | |
| 15 | Crosshair cursor | |
| 16 | Active line highlighting | |
| 17 | Highlight selection matches | |
| 18 | Keymap | |

The basic keymap contributes a single ordered list. It concatenates the close
brackets, default, search, history, fold, completion, and lint bindings. The
minimal keymap contains the default and history bindings in that order. A
binding whose command returns false permits later bindings for the same key
to run. Preserve repeated shortcuts and keep autocompletion's internal
default keymap at highest precedence. The search panel and lint commands are
available through their keymap bindings. A language remains a caller-supplied
extension, and a regular syntax highlighter takes precedence over the fallback
style.

Create both values once, as upstream does. State resolution deduplicates
repeated uses of the same extension identity and promotes a repeated identity
to the highest encountered precedence. Installing both presets can register
both keymap contributions. Preserve the identity of each upstream
constructor product, including separate calls where upstream calls the
constructor once per preset. Use shared typed editor APIs and keep host
rendering and event translation in their corresponding adapters.

## Verification plan

The pinned workspace has zero upstream executable test registrations. Keep
its upstream count at zero and record the port's tests as supplemental.
Use one shared contract suite for native OCaml and Melange/Node. Verify the
exported values and view alias, basic and minimal membership, ordered keymap
groups and repeated shortcuts, repeat installation, precedence, and useful
editor behavior through the production view. Exercise host-visible behavior
in the Melange browser harness. Validate with the pinned OCaml 5.5.2
toolchain using `dune build @all`, `dune runtest`, and
`dune build @melange-tests`.
