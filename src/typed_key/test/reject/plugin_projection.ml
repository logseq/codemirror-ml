open Codemirror_ml_typed_key

let plugin : string Plugin.t = Plugin.create ()
let rejected : int option = Plugin.project plugin (Plugin.pack plugin "value")
