# Gherkin mode parity specification

The reference is the `gherkin` export in Legacy Modes 6.5.5,
commit `cee55a6909d5497a48960d19ed7d53ce8e5d59a7`, with
Streamparser 6.0.0. The legacy package has no upstream Gherkin tests.
The OCaml export is `Codemirror_ml_legacy_modes.Gherkin.gherkin` and
implements the shared stream parser contract with private state.

## Token and state contract

- A new state recognizes Feature headings. A Feature enables Scenario,
  Scenario Outline, Examples, and Background. Background, Scenario, and
  Examples disable Background until another Feature. Scenario Outline
  preserves the current Background permission.
- Each heading except Examples prevents other headings, tags, and step
  keywords on the same line. An Examples heading can still match after a
  recognized keyword on that line and does not itself mark the line as a
  keyword line. The tokenizer recognizes headings and steps at subsequent
  token boundaries without requiring a start-of-line anchor.
- Heading spellings include their trailing colon. Step spellings are used
  verbatim, preserving case, exact spacing, spellings without a required
  trailing space, and regex alternative order when two prefixes match.
  Feature remains available after subsequent non-Feature headings.
- Outline enables placeholders and disables multiline arguments. Each step
  enables placeholders and multiline arguments. Examples disables
  placeholders and also enables multiline
  arguments. Background and Scenario disable both.
- A doc string opens with three double quotes at a token boundary where
  multiline arguments are allowed. It consumes each run of characters up to
  the next ECMAScript line terminator unless the token starts with the closing
  delimiter. Closing disables further multiline arguments until re-enabled.
- A table starts with a pipe when multiline arguments are allowed. Cells on
  the opening line use the `header` style. Any later line whose first
  non-whitespace character is a pipe uses `string` for cells. Each
  subsequent pipe token includes any immediately following whitespace.
  The first nonempty tokenized line without a leading pipe ends the table
  and disables multiline arguments. The default blank-line callback has no
  effect, but a tokenized whitespace-only line ends a table.
- After the multiline checks, token priority is comment, tag, Feature,
  Background, Scenario Outline, Examples, Scenario, step, inline string,
  placeholder, and unstyled fallback. Each call first consumes leading
  ECMAScript whitespace and includes it in the token span. Comments use
  ECMAScript dot semantics. Tags require at least one non-whitespace
  character after the at sign. Inline strings and placeholders may be
  unterminated and have no escape handling. The fallback consumes one code
  unit followed by all units up to the next at sign, quote, angle bracket
  opener, or hash.
- Positions count UTF-16 code units, including surrogate pairs and isolated
  surrogates. Copying the state produces an independent checkpoint for a
  tokenizer fork. The upstream mode defines no indentation, electric
  input, comment metadata, or custom blank-line behavior. Token merging uses
  the shared default.

## Verification

The shared OCaml suite checks all 682 keyword alternatives in enabling
contexts, including prefix overlaps. It replays full scenarios for rule
priority, state transitions, blank rows, malformed inputs, and UTF-16
boundaries. It forks checkpoints while multiline strings and tables are
open to check that independent continuations preserve tokenizer permissions.

From the repository root, regenerate the checked-in Node traces with the
pinned packages and the repository formatter.

```sh
npm install --prefix /tmp/cm-gherkin-reference --no-audit --no-fund \
  @codemirror/legacy-modes@6.5.5 @codemirror/streamparser@6.0.0
NODE_PATH=/tmp/cm-gherkin-reference/node_modules \
  node test/upstream/legacy_small/gherkin/capture_reference.mjs \
  > /tmp/cm-gherkin-reference/gherkin_reference.ml
opam exec -- ocamlformat --name=test/upstream/legacy_small/gherkin/gherkin_reference.ml \
  /tmp/cm-gherkin-reference/gherkin_reference.ml \
  > test/upstream/legacy_small/gherkin/gherkin_reference.ml
```
