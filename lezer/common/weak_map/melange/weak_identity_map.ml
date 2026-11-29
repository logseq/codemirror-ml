type ('key, 'a) t

(* A present value can itself be represented by JavaScript undefined. *)
type 'a entry = { value : 'a }

external make : unit -> ('key, 'a) t = "WeakMap" [@@mel.new]

external get_entry : ('key, 'a) t -> 'key -> 'a entry option = "get"
[@@mel.send] [@@mel.return undefined_to_opt]

external set_entry : ('key, 'a) t -> 'key -> 'a entry -> ('key, 'a) t = "set"
[@@mel.send]

let create ?hash:_ () = make ()
let get map key = Option.map (fun entry -> entry.value) (get_entry map key)
let set map key value = ignore (set_entry map key { value })
