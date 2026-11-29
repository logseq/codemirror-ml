(* CSSOM enumeration from @codemirror/lang-css src/complete.ts at
   253b0baa868d87d0a57fd9e1ac5415b20881ccaf.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. MIT. *)

let style_names : unit -> string array Js.undefined =
  [%mel.raw
    {|() => {
      if (typeof document !== "object" || !document || !document.body) return
      const {style} = document.body
      const names = []
      for (const name in style) {
        if (name !== "cssText" && name !== "cssFloat" && typeof style[name] === "string")
          names.push(name)
      }
      return names
    }|}]

let cssom =
  Codemirror_ml_lang_css.property_names (fun () ->
      Option.map Array.to_list (Js.Undefined.toOption (style_names ())))
