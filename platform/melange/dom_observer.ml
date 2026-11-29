(* Based on the MutationObserver configuration in domobserver.ts in
   @codemirror/view. Copyright (C) Marijn Haverbeke and contributors. MIT. *)

type observer
type mutation
type batch = mutation array
type constructor
type options
type t = { observer : observer; element : Dom.element }

type change =
  | Child_list of {
      added : Dom.node_list;
      removed : Dom.node_list;
      previous : Dom.node option;
      next : Dom.node option;
    }
  | Character_data of { old_value : Utf16.t option }
  | Attributes of { name : string; namespace : string option }

external constructor : Dom.window -> constructor option = "MutationObserver"
[@@mel.get] [@@mel.return undefined_to_opt]
let construct : constructor -> (batch -> unit) -> observer =
  [%mel.raw {|(constructor, callback) => new constructor(callback)|}]

external make_options :
  childList:bool -> characterData:bool -> subtree:bool -> attributes:bool ->
  characterDataOldValue:bool -> options = "" [@@mel.obj]
let options =
  make_options ~childList:true ~characterData:true ~subtree:true ~attributes:true
    ~characterDataOldValue:true

external observe : observer -> Dom.element -> options -> unit = "observe" [@@mel.send]
external disconnect : observer -> unit = "disconnect" [@@mel.send]
external take : observer -> batch = "takeRecords" [@@mel.send]

let create element on_mutations =
  let document = Dom.owner_document (Dom.node_of_element element) in
  let window = Option.bind document Dom.window in
  Option.map
    (fun constructor -> { observer = construct constructor on_mutations; element })
    (Option.bind window constructor)

let start { observer; element } = observe observer element options
let stop { observer; _ } = disconnect observer
let take_records { observer; _ } = take observer

let length = Array.length
let get = Array.get

external target : mutation -> Dom.node = "target" [@@mel.get]
external kind : mutation -> string = "type" [@@mel.get]
external added : mutation -> Dom.node_list = "addedNodes" [@@mel.get]
external removed : mutation -> Dom.node_list = "removedNodes" [@@mel.get]
external previous : mutation -> Dom.node option = "previousSibling"
[@@mel.get] [@@mel.return null_to_opt]
external next : mutation -> Dom.node option = "nextSibling"
[@@mel.get] [@@mel.return null_to_opt]
external old_value : mutation -> Utf16.t option = "oldValue"
[@@mel.get] [@@mel.return null_to_opt]
external attribute_name : mutation -> string = "attributeName" [@@mel.get]
external attribute_namespace : mutation -> string option = "attributeNamespace"
[@@mel.get] [@@mel.return null_to_opt]

let change mutation =
  match kind mutation with
  | "childList" ->
      Child_list
        { added = added mutation; removed = removed mutation;
          previous = previous mutation; next = next mutation }
  | "characterData" -> Character_data { old_value = old_value mutation }
  | "attributes" -> Attributes { name = attribute_name mutation; namespace = attribute_namespace mutation }
  | _ -> invalid_arg "Dom_observer.change: unknown mutation type"
