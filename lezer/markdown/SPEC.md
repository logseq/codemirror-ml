# Lezer Markdown port

This module ports the handwritten parser in @lezer/markdown 1.8.2
(commit `8d0600bd5aaf3b16c54399c0c19aa833079a9534`). It produces
Lezer Common trees from UTF-16 input and shares immutable node sets across
configurations without changes to the tree runtime or generated LR assets.

- Block parsing keeps a stack of composite contexts and scans input one line
  at a time. Inline parsing works on individual leaf blocks. Public callbacks
  receive typed, abstract parsing contexts.
- Configurations accept nested extension groups. Ordered callback replacement,
  node groups and highlighting, and mixed parse wrapper order follow the pin.
- Fragment reuse uses the same context hashes, block boundaries, blank-line
  cutoffs, and context checks as the pinned parser. Range gaps restore
  absolute tree offsets, including the offsets of reused subtrees.
- The shared implementation targets native and Melange. The pinned CommonMark,
  extension and incremental suites exercise the production parser. The
  integration wave verifies nested languages against the separate Nest
  wrapper and nesting suite.
