(* Based on CodeMirror language.ts, release 6.13.1, by Marijn Haverbeke and
   contributors (MIT). *)
module Description = struct
  module type Text = sig
    type t

    val equal : t -> t -> bool
    val lowercase : t -> t
    val length : t -> int
    val code_unit_at : t -> int -> int
    val sub : t -> int -> int -> t
    val index_of : t -> needle:t -> int option
    val last_index_of_code_unit : t -> int -> int option
  end

  module type Async = sig
    type 'a t

    val return : 'a -> 'a t
    val map : ('a -> 'b) -> 'a t -> 'b t
  end

  module Make (Text : Text) (Async : Async) = struct
    type filename_matcher = Text.t -> bool

    type ('support, 'error) source =
      | Ready of 'support
      | Load of {
          load : unit -> ('support, 'error) result Async.t;
          support : 'support option;
        }

    type ('support, 'error) load_state =
      | Unstarted of (unit -> ('support, 'error) result Async.t)
      | Requested of ('support, 'error) result Async.t

    type ('support, 'error) t = {
      name : Text.t;
      aliases : Text.t list;
      extensions : Text.t list;
      filename : filename_matcher option;
      mutable support : 'support option;
      mutable load_state : ('support, 'error) load_state;
    }

    let[@tail_mod_cons] rec lowercase_aliases name = function
      | [] -> [ Text.lowercase name ]
      | alias :: rest -> Text.lowercase alias :: lowercase_aliases name rest

    let create ~name ?(aliases = []) ?(extensions = []) ?filename source =
      let fetch, support =
        match source with
        | Ready support -> ((fun () -> Async.return (Ok support)), Some support)
        | Load { load; support } -> (load, support)
      in
      let aliases = lowercase_aliases name aliases in
      {
        name;
        aliases;
        extensions;
        filename;
        support;
        load_state = Unstarted fetch;
      }

    let name d = d.name
    let aliases d = d.aliases
    let extensions d = d.extensions
    let filename d = d.filename
    let support d = d.support
    let set_support d support = d.support <- support

    let load d =
      match d.load_state with
      | Requested loading -> loading
      | Unstarted fetch as unstarted ->
          let failed = ref false in
          let loading =
            Async.map
              (function
                | Ok support as result ->
                    d.support <- Some support;
                    result
                | Error _ as result ->
                    failed := true;
                    d.load_state <- unstarted;
                    result)
              (fetch ())
          in
          (* [map] can run inline, so avoid caching an already-failed load. *)
          if not !failed then d.load_state <- Requested loading;
          loading

    let extension filename =
      match Text.last_index_of_code_unit filename 0x2e with
      | None -> None
      | Some dot ->
          let start = dot + 1 in
          let length = Text.length filename - start in
          if length = 0 then None else Some (Text.sub filename start length)

    let match_filename descriptions filename =
      match
        List.find_opt
          (fun d ->
            match d.filename with None -> false | Some test -> test filename)
          descriptions
      with
      | Some _ as matched -> matched
      | None ->
          Option.bind (extension filename) (fun ext ->
              let matches = Text.equal ext in
              List.find_opt
                (fun d -> List.exists matches d.extensions)
                descriptions)

    let is_non_word_at text index =
      (* In JavaScript, /\w/.test(undefined) is true at a missing neighbor. *)
      if index < 0 || index >= Text.length text then false
      else
        let code = Text.code_unit_at text index in
        not
          ((code >= 0x30 && code <= 0x39)
          || (code >= 0x41 && code <= 0x5a)
          || code = 0x5f
          || (code >= 0x61 && code <= 0x7a))

    let fuzzy_match name alias =
      match Text.index_of name ~needle:alias with
      | None -> false
      | Some index ->
          let length = Text.length alias in
          length > 2
          || is_non_word_at name (index - 1)
             && is_non_word_at name (index + length)

    let match_language_name ?(fuzzy = true) descriptions name =
      let name = Text.lowercase name in
      let matches = Text.equal name in
      match
        List.find_opt (fun d -> List.exists matches d.aliases) descriptions
      with
      | None when fuzzy ->
          let matches = fuzzy_match name in
          List.find_opt (fun d -> List.exists matches d.aliases) descriptions
      | matched -> matched
  end
end

(* Contribution ordering follows CodeMirror language.ts and state.ts, by
   Marijn Haverbeke and contributors (MIT). *)
module Data = struct
  module Bindings = Map.Make (Int)

  type binding = ..

  type 'a key = {
    id : int;
    pack : 'a -> binding;
    unpack : binding -> 'a option;
  }

  type t = binding Bindings.t
  type contributions = { entries : t list; base : t option }

  let next_key_id = Atomic.make 0

  let rec fresh_key_id () =
    let id = Atomic.get next_key_id in
    if id = max_int then failwith "Language data key space exhausted";
    if Atomic.compare_and_set next_key_id id (id + 1) then id
    else fresh_key_id ()

  let key (type a) () : a key =
    let module Identity = struct
      type binding += Value of a
    end in
    {
      id = fresh_key_id ();
      pack = (fun value -> Identity.Value value);
      unpack = (function Identity.Value value -> Some value | _ -> None);
    }

  let empty = Bindings.empty
  let set key value data = Bindings.add key.id (key.pack value) data
  let get key data = Option.bind (Bindings.find_opt key.id data) key.unpack
  let combine ?base entries = { entries; base }

  let get_all key { entries; base } =
    let[@tail_mod_cons] rec collect = function
      | [] -> (
          match Option.bind base (get key) with
          | None -> []
          | Some value -> [ value ])
      | data :: rest -> (
          match get key data with
          | None -> collect rest
          | Some value -> value :: collect rest)
    in
    collect entries
end
