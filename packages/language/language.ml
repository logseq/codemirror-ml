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

    type ('support, 'error) t = {
      name : Text.t;
      aliases : Text.t list;
      extensions : Text.t list;
      filename : filename_matcher option;
      fetch : unit -> ('support, 'error) result Async.t;
      mutable support : 'support option;
      mutable loading : ('support, 'error) result Async.t option;
    }

    let create ~name ?(aliases = []) ?(extensions = []) ?filename source =
      let fetch, support =
        match source with
        | Ready support -> ((fun () -> Async.return (Ok support)), Some support)
        | Load { load; support } -> (load, support)
      in
      let aliases = List.map Text.lowercase (aliases @ [ name ]) in
      { name; aliases; extensions; filename; fetch; support; loading = None }

    let name d = d.name
    let aliases d = d.aliases
    let extensions d = d.extensions
    let filename d = d.filename
    let support d = d.support
    let set_support d support = d.support <- support

    let load d =
      match d.loading with
      | Some loading -> loading
      | None ->
          let failed = ref false in
          let loading =
            Async.map
              (function
                | Ok support as result ->
                    d.support <- Some support;
                    result
                | Error _ as result ->
                    failed := true;
                    d.loading <- None;
                    result)
              (d.fetch ())
          in
          (* [map] can run inline, so avoid caching an already-failed load. *)
          if not !failed then d.loading <- Some loading;
          loading

    let extension filename =
      let length = Text.length filename in
      let rec find index =
        if index < 0 then None
        else if Text.code_unit_at filename index <> 0x2e then find (index - 1)
        else if index = length - 1 then None
        else Some (Text.sub filename (index + 1) (length - index - 1))
      in
      find (length - 1)

    let match_filename descriptions filename =
      match
        List.find_opt
          (fun d ->
            Option.fold ~none:false ~some:(fun test -> test filename) d.filename)
          descriptions
      with
      | Some _ as matched -> matched
      | None ->
          Option.bind (extension filename) (fun ext ->
              List.find_opt
                (fun d -> List.exists (Text.equal ext) d.extensions)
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
      match
        List.find_opt
          (fun d -> List.exists (Text.equal name) d.aliases)
          descriptions
      with
      | None when fuzzy ->
          List.find_opt
            (fun d -> List.exists (fuzzy_match name) d.aliases)
            descriptions
      | matched -> matched
  end
end

(* Contribution ordering follows CodeMirror language.ts and state.ts, by
   Marijn Haverbeke and contributors (MIT). *)
module Data = struct
  type binding = ..
  type 'a key = { pack : 'a -> binding; unpack : binding -> 'a option }
  type t = binding list

  let key (type a) () : a key =
    let module Identity = struct
      type binding += Value of a
    end in
    {
      pack = (fun value -> Identity.Value value);
      unpack = (function Identity.Value value -> Some value | _ -> None);
    }

  let empty = []

  let set key value data =
    key.pack value
    :: List.filter (fun binding -> Option.is_none (key.unpack binding)) data

  let get key data = List.find_map key.unpack data

  let combine ?base contributions =
    match base with
    | None -> contributions
    | Some base -> contributions @ [ base ]

  let get_all key = List.filter_map (get key)
end
