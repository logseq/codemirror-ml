# Production State integration for Merge and Collab

The reference revisions are Merge 6.13.0 at `d206cc871bf9f8bdaaa46e1030265da8bce468b5`
and Collab 6.1.1 at `b793fbc1992bdcad24e7c366b12b4c1e8d245327`.
This slice runs against the shared State library on Native and Melange.

## Merge chunks

Expose chunk construction and both incremental update directions directly for
`State.Text.t` and `State.Change_desc.t`. Read document lengths and line
boundaries from the rope, slice only the requested UTF-16 spans, and keep the
existing diff alignment, precision, and unaffected-chunk sharing. Run the
twelve upstream chunk fixtures through the production entry points. Verify
an incremental edit with a line boundary and both paired and unpaired
surrogate code units. Track split and unified views and editor dispatch
integration in the parity matrix.

## Collaboration

Expose authority rebasing over State change sets, change descriptions, and
effects. Keep the established error contract for incompatible changes.
Preserve acknowledgement ordering, tie ordering, and absent versus
present-empty effects.

Use a State extension with a configuration facet and a collaboration field
for headless clients. The extension assigns its generated ID when constructed.
The field holds the confirmed version and the local queue. Keep the original
transaction for each pending update. Increment the version for all received
entries, acknowledge the local prefix in authority order, remap foreign
changes and effects through the remaining local updates, and remap pending
updates through remote changes. A receive-only acknowledgement carries the
private collaboration annotation. A foreign update also carries the remote and
exclude-from-history annotations and disables transaction filtering, as
upstream does. Preserve effect-only transactions and effect order.

Use the existing Commands history algebra through a State adapter for
grouping, remote mapping and replay. Headless history replay produces a State
transaction that the caller can apply or dispatch. The rebased-undo case
starts with conflicting local replacements and must converge to `? two`
after undo and synchronization. Port the authority and client fixtures
against these production entry points on both backends. Keep transport,
network scheduling, and View command dispatch outside this slice.

## Verification

Run `dune build @all`, `dune runtest`, and `dune build @melange-tests`.
Record exact source-case counts and remaining integration gaps in the parity
matrix. Keep document positions in UTF-16 code units, bound work to the
existing incremental chunk windows, and avoid repeated full scans of a batch
of collaboration updates.
