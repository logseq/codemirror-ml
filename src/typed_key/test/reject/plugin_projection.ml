open Codemirror_ml_view.Extension

let plugin : string View_plugin.t = View_plugin.create ()

let rejected : int option =
  View_plugin.project plugin (View_plugin.pack plugin "value")
