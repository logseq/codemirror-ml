(lang dune 3.21)

(using melange 0.1)

(name codemirror-ml)

(generate_opam_files true)

(source
 (github logseq/codemirror-ml))

(license MIT)

(authors "Logseq contributors")

(maintainers "Logseq maintainers")

(package
 (name codemirror-ml)
 (synopsis "CodeMirror 6 port for native OCaml and Melange")
 (description
  "An OCaml port of CodeMirror 6 under development, with shared editor libraries and platform-specific adapters.")
 (depends
  (ocaml (= 5.5.2))
  (dune (= 3.24.2))
  (melange (= 7.0.1-55))
  (alcotest :with-test)))
