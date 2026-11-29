# Collab parity fixtures

These fixtures target [`@codemirror/collab` 6.1.1 at `b793fbc1992bdcad24e7c366b12b4c1e8d245327`](https://code.haverbeke.berlin/codemirror/collab/src/commit/b793fbc1992bdcad24e7c366b12b4c1e8d245327).

Run the same fixture suite with either backend from the repository root.

```sh
opam exec -- dune runtest test/upstream/collab
opam exec -- dune build @test/upstream/collab/melange/melange-tests
```

The fixture runner drives the public `Collab.rebase_updates` entry point
through stale sends, repeat sends, and interleaved authority updates.
Each scripted case checks the upstream expected document at the authority
and every peer. The randomized case preserves the upstream schedule count,
peer count, edit generation, and convergence check, with deterministic
OCaml seeds and a concrete event trace on failure.

The harness schedules peer activity and stores the authority log. All
document edits, maps, undo/redo operations, and effect updates go through
the production State, Collab, and Commands APIs. A fixed nonzero State clock
keeps edits in the same history grouping interval regardless of test speed.

## Authority fixture mapping

The source is [`test/test-rebasing-collab.ts`](https://code.haverbeke.berlin/codemirror/collab/src/commit/b793fbc1992bdcad24e7c366b12b4c1e8d245327/test/test-rebasing-collab.ts).

| Upstream case in `rebasing collab` | Coverage |
| --- | --- |
| works for simple cases | Scripted, `abcde` |
| works for multiple rebased changes | Scripted, `0abcde` |
| works for multiple peer changes | Scripted, `01abcde` |
| works with local unconfirmed changes | Scripted, `0xyz` |
| works with multiple local unconfirmed changes | Scripted, `!x01yz` |
| works with local changes sandwiched between peer changes | Scripted, `UVW-XY!Z` |
| works when multiple sets of local changes are in-flight | Scripted, `AB1XY2Z.3?` |
| can handle two changesets from the same client on top of each other | Scripted, `ay?yyxde` |
| properly undoes rebased changes | Scripted, `? two` after undoing a rebased replacement |
| works for random input | 100 seeded schedules of 10–109 events involving three possible peers and three candidate edits per typing event |

The supplemental case `authority rebasing maps optional effects in the
updated coordinates` checks mapping after a local insert and a foreign
deletion. It checks shifted and dropped effects, survivor order, and
preservation of absent and present-empty effect lists.

## Client fixture mapping

The source is [`test/test-collab.ts`](https://code.haverbeke.berlin/codemirror/collab/src/commit/b793fbc1992bdcad24e7c366b12b4c1e8d245327/test/test-collab.ts).

| Upstream case in `collab` | Coverage |
| --- | --- |
| converges for simple changes | `...hiok!` after four alternating edits |
| converges for multiple local changes | `hiXYAB` after a delayed client's batch |
| converges with three peers | `XYUVAB` |
| converges with three peers with multiple steps | `XYUVAB` with delayed updates |
| supports undo | `AB` after undo, then `bABC` after new edits |
| supports redo | `abABC` after undo, redo, and new edits |
| supports deep undo | Four undo/redo checkpoints and final `hello! bye` |
| support undo with clashing events | `DoBC!A`, then `o!A`, with selection head 3 |
| handles conflicting steps | `ace` after overlapping edits and local undos |
| can undo simultaneous typing | `A12 Bxy`, `A Bxy`, then `A B` with grouped undo |
| allows you to set the initial version | Confirmed version 20 |
| client ids survive reconfiguration | Same ID after root reconfiguration with the same extension |
| associates transaction info with local changes | Exact originating transaction identity |
| supports shared effects | Intermediate marks on each client, final `BhellAo` and `2-4=a,4-7=b` on both clients |

The supplemental UTF-16 receive and echo case checks a remote deletion
of a surrogate pair beside a lone surrogate, filter bypass, remote
annotations, originating transaction identity after remapping, and the
confirmed version after a local acknowledgement.

## Integration contract

The production module uses State ChangeSet, ChangeDesc and StateEffect.
The caller supplies an ordered authority suffix for the exact
submitted base version, with stable unique client IDs and updates ordered by
creation within each client. The rebasing call takes descriptions of the
already accepted changes, allowing the authority to omit their inserted text
and effects for that operation. A client uses the full wire updates to build
a receive transaction, then applies or dispatches that transaction.
