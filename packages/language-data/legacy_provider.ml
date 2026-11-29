(* Resolve the stream mode exports used by CodeMirror language-data 6.5.2. *)
open Codemirror_ml_legacy_modes
module Language = Codemirror_ml_language.Language
module Stream_language = Codemirror_ml_language.Stream_parser

let support parser =
  Some (Language.Support.create (Stream_language.define_legacy parser))

let find ~module_name ~export =
  match module_name, export with
  | "apl", "apl" -> support Apl.apl
  | "asciiarmor", "asciiArmor" -> support Asciiarmor.ascii_armor
  | "asn1", "asn1" -> support (Asn1.asn1 ())
  | "asterisk", "asterisk" -> support Asterisk.asterisk
  | "brainfuck", "brainfuck" -> support Brainfuck.brainfuck
  | "clike", "csharp" -> support Clike.csharp
  | "clike", "dart" -> support Clike.dart
  | "clike", "kotlin" -> support Clike.kotlin
  | "clike", "objectiveC" -> support Clike.objective_c
  | "clike", "objectiveCpp" -> support Clike.objective_cpp
  | "clike", "scala" -> support Clike.scala
  | "clike", "squirrel" -> support Clike.squirrel
  | "clojure", "clojure" -> support Clojure.clojure
  | "cmake", "cmake" -> support Cmake.cmake
  | "cobol", "cobol" -> support Cobol.cobol
  | "coffeescript", "coffeeScript" -> support Coffeescript.coffee_script
  | "commonlisp", "commonLisp" -> support Commonlisp.common_lisp
  | "crystal", "crystal" -> support Crystal.crystal
  | "css", "gss" -> support Css.gss
  | "cypher", "cypher" -> support Cypher.cypher
  | "d", "d" -> support D.d
  | "diff", "diff" -> support Diff.diff
  | "dockerfile", "dockerFile" -> support Dockerfile.docker_file
  | "dtd", "dtd" -> support Dtd.dtd
  | "dylan", "dylan" -> support Dylan.dylan
  | "ebnf", "ebnf" -> support Ebnf.ebnf
  | "ecl", "ecl" -> support Ecl.ecl
  | "eiffel", "eiffel" -> support Eiffel.eiffel
  | "elm", "elm" -> support Elm.elm
  | "erlang", "erlang" -> support Erlang.erlang
  | "factor", "factor" -> support Factor.factor
  | "fcl", "fcl" -> support Fcl.fcl
  | "forth", "forth" -> support Forth.forth
  | "fortran", "fortran" -> support Fortran.fortran
  | "gas", "gas" -> support Gas.gas
  | "gherkin", "gherkin" -> support Gherkin.gherkin
  | "groovy", "groovy" -> support Groovy.groovy
  | "haskell", "haskell" -> support Haskell.haskell
  | "haxe", "haxe" -> support Haxe.haxe
  | "haxe", "hxml" -> support Haxe.hxml
  | "http", "http" -> support Http.http
  | "idl", "idl" -> support Idl.idl
  | "javascript", "jsonld" -> support Javascript.jsonld
  | "julia", "julia" -> support Julia.julia
  | "livescript", "liveScript" -> support Livescript.live_script
  | "lua", "lua" -> support Lua.lua
  | "mathematica", "mathematica" -> support Mathematica.mathematica
  | "mbox", "mbox" -> support Mbox.mbox
  | "mirc", "mirc" -> support Mirc.mirc
  | "mllike", "fSharp" -> support Mllike.f_sharp
  | "mllike", "oCaml" -> support Mllike.o_caml
  | "mllike", "sml" -> support Mllike.sml
  | "modelica", "modelica" -> support Modelica.modelica
  | "mscgen", "mscgen" -> support Mscgen.mscgen
  | "mscgen", "msgenny" -> support Mscgen.msgenny
  | "mscgen", "xu" -> support Mscgen.xu
  | "mumps", "mumps" -> support Mumps.mumps
  | "nginx", "nginx" -> support Nginx.nginx
  | "nsis", "nsis" -> support Nsis.nsis
  | "ntriples", "ntriples" -> support Ntriples.ntriples
  | "octave", "octave" -> support Octave.octave
  | "oz", "oz" -> support Oz.oz
  | "pascal", "pascal" -> support Pascal.pascal
  | "perl", "perl" -> support Perl.perl
  | "pig", "pig" -> support Pig.pig
  | "powershell", "powerShell" -> support Powershell.power_shell
  | "properties", "properties" -> support Properties.properties
  | "protobuf", "protobuf" -> support Protobuf.protobuf
  | "pug", "pug" -> support Pug.pug
  | "puppet", "puppet" -> support Puppet.puppet
  | "python", "cython" -> support Python.cython
  | "q", "q" -> support Q.q
  | "r", "r" -> support R.r
  | "rpm", "rpmChanges" -> support Rpm.rpm_changes
  | "rpm", "rpmSpec" -> support Rpm.rpm_spec
  | "ruby", "ruby" -> support Ruby.ruby
  | "sas", "sas" -> support Sas.sas
  | "scheme", "scheme" -> support Scheme.scheme
  | "shell", "shell" -> support Shell.shell
  | "sieve", "sieve" -> support Sieve.sieve
  | "smalltalk", "smalltalk" -> support Smalltalk.smalltalk
  | "solr", "solr" -> support Solr.solr
  | "sparql", "sparql" -> support Sparql.sparql
  | "spreadsheet", "spreadsheet" -> support Spreadsheet.spreadsheet
  | "sql", "esper" -> support Sql.esper
  | "stex", "stex" -> support Stex.stex
  | "stylus", "stylus" -> support Stylus.stylus
  | "swift", "swift" -> support Swift.swift
  | "tcl", "tcl" -> support Tcl.tcl
  | "textile", "textile" -> support Textile.textile
  | "tiddlywiki", "tiddlyWiki" -> support Tiddlywiki.tiddly_wiki
  | "tiki", "tiki" -> support Tiki.tiki
  | "toml", "toml" -> support Toml.toml
  | "troff", "troff" -> support Troff.troff
  | "ttcn", "ttcn" -> support Ttcn.ttcn
  | "ttcn-cfg", "ttcnCfg" -> support Ttcn_cfg.ttcn_cfg
  | "turtle", "turtle" -> support Turtle.turtle
  | "vb", "vb" -> support Vb.vb
  | "vbscript", "vbScript" -> support Vbscript.vb_script
  | "velocity", "velocity" -> support Velocity.velocity
  | "verilog", "verilog" -> support Verilog.verilog
  | "vhdl", "vhdl" -> support Vhdl.vhdl
  | "webidl", "webIDL" -> support Webidl.web_idl
  | "xquery", "xQuery" -> support Xquery.x_query
  | "yacas", "yacas" -> support Yacas.yacas
  | "z80", "z80" -> support Z80.z80
  | _ -> None
