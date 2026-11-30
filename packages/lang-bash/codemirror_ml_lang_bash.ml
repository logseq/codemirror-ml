(* Adapted from @fig/lezer-bash src/highlight.js at
   e975830d34e523c709801ea11c0c00dcfbe66616 (MIT, see LICENSE). *)

open Codemirror_ml_language
module Highlight = Codemirror_ml_lezer_highlight.Highlight

let highlighting =
  let open Highlight.Tags in
  match
    Highlight.style_tags
      [
        ("while do done until for in case esac if then elif else fi", [ control_keyword ]);
        ("IORedirect = +=", [ operator ]);
        ("&& || |", [ logic_operator ]);
        ("( ) $(", [ paren ]);
        ("{ } ${", [ brace ]);
        ("RawString String AnsiCString", [ string ]);
        ("VariableName EnvironmentVariable Functionname", [ variable_name ]);
        ("Comment", [ comment ]);
        ("CommandName/Literal", [ function_ variable_name ]);
        ("; &", [ separator ]);
      ]
  with
  | Ok source -> source
  | Error _ -> invalid_arg "Invalid Bash highlight selector"

let bash_language =
  let open Language.Data in
  let language_data =
    empty
    |> set comment_tokens
         { line = Some (Codemirror_ml_state.Utf16.of_utf8 "#"); block = None }
  in
  match Lezer_lr.Parse.deserialize (Parser_data.spec ~highlighting ()) with
  | Error message -> failwith ("Invalid Bash parser tables: " ^ message)
  | Ok parser -> Language.Lr_language.define ~name:"bash" ~language_data parser

let bash () = Language.Support.create (Language.Lr_language.language bash_language)
