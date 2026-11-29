val mount : Dom.root -> ?nonce:Js.String.t -> Style_mod.t list -> unit
(** Mount compiled style modules with the cascade and sink lifecycle of
    style-mod 4.1.5. A constructed stylesheet is shared by eligible roots of
    the same document. Otherwise each root uses its own style tag. [nonce]
    applies to style tags and an empty nonce leaves the attribute unchanged.
    CSSOM insertion can raise browser exceptions. *)
