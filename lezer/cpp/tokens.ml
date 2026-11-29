(* Adapted from @lezer/cpp 1.1.6, src/tokens.js, at
   c6585ded0c374a238e5deb822df848ee145548f6. See LICENSE. *)

open Lezer_lr
module Input = Token.Input_stream
module Terms = Parser_data.Terms

let consume input = ignore (Input.advance input)

let raw_string =
  Token.external_ (fun input _ ->
      let next char = Input.next input = Char.code char in
      (* Raw string prefixes are R, LR, uR, UR, and u8R. *)
      if next 'L' || next 'U' then consume input
      else if next 'u' then (
        consume input;
        if next '8' then consume input);
      if next 'R' then (
        consume input;
        if next '"' then (
          consume input;
          let rec read_marker reversed =
            let code = Input.next input in
            if code = Char.code '(' then (
              consume input;
              Some (Array.of_list (List.rev reversed)))
            else if code <= 13 || code = Char.code ' ' || code = Char.code ')'
            then None
            else (
              consume input;
              read_marker (code :: reversed))
          in
          match read_marker [] with
          | None -> ()
          | Some marker ->
              let length = Array.length marker in
              let rec closing index =
                if index = length then
                  Input.peek input (index + 1) = Char.code '"'
                else
                  Input.peek input (index + 1) = marker.(index)
                  && closing (index + 1)
              in
              let rec scan () =
                if Input.next input < 0 then
                  Input.accept_token input Terms.t_RawString
                else if next ')' && closing 0 then
                  Input.accept_token input Terms.t_RawString
                    ~end_offset:(length + 2)
                else (
                  consume input;
                  scan ())
              in
              scan ())))

let fallback =
  Token.external_ ~extend:true (fun input _ ->
      if Input.next input = Char.code '>' then (
        if
          (* The regular tokenizer sees a shift operator in this position. *)
          Input.peek input 1 = Char.code '>'
        then
          Input.accept_token input Terms.t_templateArgsEndFallback ~end_offset:1)
      else
        let rec macro_name length saw_letter =
          let code = Input.next input in
          if Char.code 'A' <= code && code <= Char.code 'Z' then (
            consume input;
            macro_name (length + 1) true)
          else if Char.code 'a' <= code && code <= Char.code 'z' then ()
          else if
            code = Char.code '_'
            || (Char.code '0' <= code && code <= Char.code '9')
          then (
            consume input;
            macro_name (length + 1) saw_letter)
          else if saw_letter && length > 1 then
            Input.accept_token input Terms.t_MacroName
        in
        macro_name 0 false)
