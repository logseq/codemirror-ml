# Collab authority parity fixtures

These fixtures target [`@codemirror/collab` 6.1.1 at `bf7e21fc94eca5fdea5212cadc8be725bd72d3df`](https://code.haverbeke.berlin/codemirror/collab/src/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df).

Run the same fixture suite with either backend from the repository root.

```sh
opam exec -- dune runtest test/upstream/collab
opam exec -- dune build @test/upstream/collab/melange/melange-tests
```

The fixture runner drives the public `Collab.Make(Ops).rebase_updates` entry
point through stale sends, repeat sends, and interleaved authority updates.
Each scripted case checks the upstream expected document at the authority
and every peer. The randomized case preserves the upstream schedule count,
peer count, edit generation, and convergence check, with deterministic
OCaml seeds and a concrete event trace on failure.

`Change_model` is a test-only ASCII edit script with real application,
composition, mapping, and effect positions. It provides the change algebra
independently of the port's production State implementation. `Fixtures`
also contains a small text-only peer simulator for applying authority
updates and rebasing pending local changes. These supports let the suite
exercise authority behavior before editor state and history are available.

## Authority fixture mapping

The source is [`test/test-rebasing-collab.ts`](https://code.haverbeke.berlin/codemirror/collab/src/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df/test/test-rebasing-collab.ts).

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
| properly undoes rebased changes | Blocked on editor transactions and history's rebased inverse |
| works for random input | 100 seeded schedules of 10–109 events involving three possible peers and three candidate edits per typing event |

The supplemental case `authority rebasing maps optional effects in the
updated coordinates` checks mapping after a local insert and a foreign
deletion. It checks shifted and dropped effects, survivor order, and
preservation of absent and present-empty effect lists.

## Client fixture dependencies

All cases in [`test/test-collab.ts`](https://code.haverbeke.berlin/codemirror/collab/src/commit/bf7e21fc94eca5fdea5212cadc8be725bd72d3df/test/test-collab.ts)
remain blocked on the production client extension and editor state.

| Upstream case in `collab` | Additional dependency |
| --- | --- |
| converges for simple changes | Client queue, receive and sendable updates |
| converges for multiple local changes | Client queue and transaction remapping |
| converges with three peers | Client queues and receive transactions |
| converges with three peers with multiple steps | Client queues and receive transactions |
| supports undo | History undo |
| supports redo | History redo |
| supports deep undo | Mapped history and undo/redo |
| support undo with clashing events | Mapped history and selection |
| handles conflicting steps | Mapped history through overlapping edits |
| can undo simultaneous typing | History grouping |
| allows you to set the initial version | Collab state field initialization |
| client ids survive reconfiguration | Facets and extension reconfiguration |
| associates transaction info with local changes | Original transaction identity |
| supports shared effects | State effects, marks, and receive transactions |

## Integration contract

The production module takes typed ChangeSet, ChangeDesc and StateEffect
operations. The caller supplies an ordered authority suffix for the exact
submitted base version, with stable unique client IDs and updates ordered by
creation within each client. The State adapter owns UTF-16 positions,
position mapping, and errors from incompatible change lengths. The package
uses the adapter's error type throughout. The caller supplies already
accepted changes as descriptions, so the log can omit their inserted text
and effects for this operation.
