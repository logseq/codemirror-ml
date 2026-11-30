open Lezer_common
module Highlight = Codemirror_ml_lezer_highlight.Highlight
module Lexer = Codemirror_ml_language.Stream_parser
module Stream = Codemirror_ml_streamparser.String_stream
module Tokenizer = Codemirror_ml_streamparser.Stream_parser

let top = Node_type.define ~name:"Scriptlet" ~top:true 0

let styled_tokens =
  let open Highlight.Tags in
  [
    ("atom", atom);
    ("builtin", standard variable_name);
    ("comment", comment);
    ("def", definition variable_name);
    ("keyword", keyword);
    ("meta", meta);
    ("number", number);
    ("operator", operator);
    ("property", property_name);
    ("propertyName", property_name);
    ("string", string);
    ("string-2", special string);
    ("tag", tag_name);
    ("type", type_name);
    ("variable", variable_name);
    ("variableName.special", special variable_name);
  ]
  |> List.mapi (fun i (name, tag) ->
      let props =
        match Highlight.style_tags [ (name, [ tag ]) ] with
        | Ok source -> [ Node_type.Source source ]
        | Error _ -> invalid_arg ("Invalid scriptlet highlight selector: " ^ name)
      in
      (name, Node_type.define ~name ~props (i + 1)))

let create (tokenizer : (_, _) Tokenizer.t) =
  Parser.create (fun input _ ranges ->
      let first = (List.hd ranges).Range.from in
      let remaining = ref ranges and pos = ref first and nodes = ref [] in
      let state = tokenizer.start_state 2 and stop = ref max_int in
      let parse_line from to_ =
        let line = Input.read input ~from ~to_ in
        if Input.Text.length line = 0 then tokenizer.blank_line state 2
        else
          let stream = Stream.create ~tab_size:4 ~indent_unit:2 line in
          while not (Stream.eol stream) do
            let start = Stream.pos stream in
            match Lexer.read_token tokenizer stream state with
            | Error Failed_to_advance ->
                (* Leave a unit unstyled if the tokenizer cannot recover. *)
                Stream.set_pos stream (start + 1)
            | Ok None -> ()
            | Ok (Some name) ->
                List.assoc_opt name styled_tokens
                |> Option.iter (fun node ->
                    let length = Stream.pos stream - start in
                    let token = Tree.make node [||] ~length in
                    nodes := (from + start - first, Tree.Node token) :: !nodes)
          done
      in
      let rec line_end text limit i =
        if i = limit then i
        else
          match Input.Text.get text i with
          | 0x0a | 0x0d -> i
          | _ -> line_end text limit (i + 1)
      in
      let finish () =
        Partial_parse.Done
          (Tree.make top (Array.of_list (List.rev !nodes)) ~length:(!pos - first))
      in
      let rec advance () =
        match !remaining with
        | [] -> finish ()
        | _ when !pos >= !stop -> finish ()
        | range :: rest when !pos >= range.Range.to_ ->
            remaining := rest;
            (match rest with next :: _ -> pos := next.Range.from | [] -> ());
            advance ()
        | range :: _ ->
            let to_ = min !stop range.to_ in
            let start = !pos in
            let rec find_line_end from =
              let chunk = Input.chunk input ~from in
              let offset = line_end chunk (min (to_ - from) (Input.Text.length chunk)) 0 in
              let next = from + offset in
              if next = to_ || offset < Input.Text.length chunk then next
              else find_line_end next
            in
            let finish_line = find_line_end start in
            parse_line start finish_line;
            let break_length =
              if finish_line = to_ then 0
              else
                let breaks =
                  Input.read input ~from:finish_line ~to_:(min to_ (finish_line + 2))
                in
                if Input.Text.length breaks = 2
                   && Input.Text.get breaks 0 = 0x0d
                   && Input.Text.get breaks 1 = 0x0a
                then 2
                else 1
            in
            pos := finish_line + break_length;
            Partial_parse.More
      in
      Partial_parse.create ~advance ~parsed_pos:(fun () -> !pos)
        ~stop_at:(fun pos -> stop := pos))
