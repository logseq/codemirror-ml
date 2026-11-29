# Legacy format mode parity

The contract is derived from Legacy Modes 6.5.5, commit
`cee55a6909d5497a48960d19ed7d53ce8e5d59a7`, and Streamparser 6.0.0.
The pinned package has no upstream test suite. These fixtures record calls
to its mode exports with the pinned StringStream and use UTF-16 code-unit
ranges. A null or undefined style is unstyled. The same OCaml tests run
natively and through Melange.

| Mode | Observable behavior |
| --- | --- |
| Diff | Style from the first character, with separate error spans for trailing ASCII spaces or tabs and for whitespace-only lines. |
| ASCII Armor | Begin marker, optional headers, blank-line body transition, base64 runs, and end markers with exactly the opening type. Invalid lines follow phase-specific recovery. |
| Properties | Leading indentation, section headers, comment markers, both separators, and backslash continuation across lines. |
| Protobuf | Ordered number patterns, quoted strings with doubled delimiters, ASCII keyword boundaries, UTF-16 identifiers, single-line comments, and ordered keyword completions. |
| TOML | Quoted keys and values, delimiter-specific multiline strings, escape handling, arrays across lines, section headers, dates, booleans, and numbers. |
| YAML | Whitespace-sensitive comments and keys, document and container markers, block literal indentation, pair values, and escaped inline punctuation. |
| HTTP | Request and response lines, status classes, header folding, malformed input recovery, and blank-line body transitions. |
| Mbox | Envelope separators and addresses, standard and custom header rules, folded values, subject emphasis, and ordered header completions. |

Each mode exposes the pinned name and default token merging. None in this
group defines indentation or electric-input callbacks. Protobuf and Mbox
provide completion strings in source order, TOML and YAML provide a line
comment marker, and the other modes carry no language metadata. Copied state
must remain independent when one of two continuations is advanced first.

The pinned TOML tokenizer stalls if a quoted segment starts with a line
separator such as U+2028. The OCaml scanner consumes that code unit as part of
the string and preserves the quote state. A separate progress case covers this
recovery without running the stalled oracle.
