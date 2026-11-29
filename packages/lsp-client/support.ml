let commands =
  Plugin.keymap
    ~prevent_default:(fun key -> key <> "Escape")
    (Formatting.format_keymap @ Rename.rename_keymap
   @ Definition.jump_to_definition_keymap @ References.find_references_keymap)

let language_server_extensions ?completion_host ?rename_host ?references_host ()
    =
  Codemirror_ml_state.Extension.group
    ([
       Completion.server_completion ?host:completion_host ();
       Hover.hover_tooltips ();
       commands;
       Signature.signature_help ();
       Diagnostics.extension;
     ]
    @ Option.to_list (Option.map Rename.extension rename_host)
    @ Option.to_list (Option.map References.extension references_host))

let create ?(config = Client.default_config) ?host ?completion_host ?rename_host
    ?references_host ~scheduler () =
  let editor_extensions =
    language_server_extensions ?completion_host ?rename_host ?references_host ()
  in
  let config =
    {
      config with
      extensions = config.extensions @ [ Diagnostics.client_extension ];
    }
  in
  let connection =
    Plugin.create ~config ?host ~editor_extensions ~scheduler ()
  in
  let _unsubscribe = Diagnostics.server_diagnostics connection in
  connection
