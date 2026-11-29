# Pinned Lezer generator runtime tests

The suite ports all 31 cases in
[`test/test-parse.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/test-parse.ts)
and all 86 runnable examples across 49 grammars in
[`test/test-cases.ts`](https://code.haverbeke.berlin/lezer/generator/src/commit/fb36fac862d045f012c45b0162c8cd826e5529c0/test/test-cases.ts).
The examples compare the JavaScript parser's exact tree serialization, ordered
node spans in UTF-16 code units, and node type properties. The direct ports also
check cursor operations, partial parsing, mixed-language resolution, and
physical reuse of persistent syntax storage against upstream expectations.

## Regenerate fixtures

From the repository root, using Node.js 24:

```sh
git clone https://code.haverbeke.berlin/lezer/generator ../lezer-generator
git -C ../lezer-generator checkout --detach fb36fac862d045f012c45b0162c8cd826e5529c0
npm ci --ignore-scripts --prefix tooling/lezer_lr/generator
node tooling/lezer_lr/generator/generate.mjs ../lezer-generator
```

The script reads grammar sources from the pinned Git commit and runs the
published `@lezer/generator` 1.8.1, `@lezer/lr` 1.4.13, and `@lezer/common`
1.5.7 from the npm lockfile. Their release commits are
`fb36fac862d045f012c45b0162c8cd826e5529c0`,
`df257eb65972a2eefef4c938108c6a0a5363eef5`, and
`885cff0d1b1623eb4c684ae2dda0e14624cb4543`, respectively.
The OCaml suite consumes the checked-in v14 tables and snapshots. Its native
build and runtime do not require Node.js.

## Run

```sh
opam exec -- dune runtest test/upstream/lezer_lr/generator
opam exec -- dune build @test/upstream/lezer_lr/generator/melange-tests
```

## Generator-only coverage

The following 17 cases in `test/test-cases.ts` stop at grammar generation and
produce no serialized LR parser. Regeneration runs their original diagnostic
checks against the pinned JS generator.

| Test | Diagnostic |
| --- | --- |
| BadGroup fails | cannot define a group |
| BadPseudoProp fails | (did you mean '@name'?) |
| ConflictingTopName fails | Duplicate definition |
| CyclicPrec fails | Cyclic token precedence relation between A, B |
| EmptyChoice fails | empty expression in choice |
| EmptyToken fails | zero-length |
| ExplicitConflict fails | Overlapping tokens |
| InconsistentSkip fails | Inconsistent skip sets |
| InvalidTokenArg fails | Reference to token rule 'bar', which isn't found |
| LocalTokensBadMix fails | Tokens from a local token group used together with other tokens (stringEnd with the double quote token) |
| LocalTokensBadSkip fails | Tokens from a local token group used together with other tokens (stringEnd with the space token) |
| OverlappingGroup fails | overlap |
| OverlappingToken fails | Overlapping tokens |
| RecursiveToken fails | recursion in token rules |
| SpecializeWrong fails | Conflicting specialization |
| UndefinedTokenRule fails | Reference to token rule 'y', which isn't found |
| WrongTokenArgs fails | Incorrect number of arguments |

The separate `test/test-test.ts` case **handle parser error** tests invalid
input to the generator's test-file reader. It does not exercise the LR
runtime.
