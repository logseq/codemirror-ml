(* Ported from @codemirror/legacy-modes mode/nginx.js at
   cee55a6909d5497a48960d19ed7d53ce8e5d59a7.
   Copyright (C) 2018-2021 by Marijn Haverbeke and others. See LICENSE. *)

module Stream = Mode.Stream
module Text = Mode.Text

type tokenizer = Base | C_comment | Sgml_comment | Single_quote | Double_quote
type context = Block | Media | Media_block | Rule

type stack =
  | Empty
  | Frame of { context : context; parent : stack; depth : int }

type state = { mutable tokenizer : tokenizer; mutable stack : stack }

type lexeme =
  | Keyword
  | Control_keyword
  | Meta
  | Media_directive
  | Comment
  | Quoted
  | Variable
  | Open_brace
  | Close_brace
  | Semicolon
  | Punctuation

let directive = function
  | "break" | "return" | "rewrite" | "set" | "accept_mutex"
  | "accept_mutex_delay" | "access_log" | "add_after_body" | "add_before_body"
  | "add_header" | "addition_types" | "aio" | "alias" | "allow"
  | "ancient_browser" | "ancient_browser_value" | "auth_basic"
  | "auth_basic_user_file" | "auth_http" | "auth_http_header"
  | "auth_http_timeout" | "autoindex" | "autoindex_exact_size"
  | "autoindex_localtime" | "charset" | "charset_types"
  | "client_body_buffer_size" | "client_body_in_file_only"
  | "client_body_in_single_buffer" | "client_body_temp_path"
  | "client_body_timeout" | "client_header_buffer_size"
  | "client_header_timeout" | "client_max_body_size" | "connection_pool_size"
  | "create_full_put_path" | "daemon" | "dav_access" | "dav_methods"
  | "debug_connection" | "debug_points" | "default_type" | "degradation"
  | "degrade" | "deny" | "devpoll_changes" | "devpoll_events" | "directio"
  | "directio_alignment" | "empty_gif" | "env" | "epoll_events" | "error_log"
  | "eventport_events" | "expires" | "fastcgi_bind" | "fastcgi_buffer_size"
  | "fastcgi_buffers" | "fastcgi_busy_buffers_size" | "fastcgi_cache"
  | "fastcgi_cache_key" | "fastcgi_cache_methods" | "fastcgi_cache_min_uses"
  | "fastcgi_cache_path" | "fastcgi_cache_use_stale" | "fastcgi_cache_valid"
  | "fastcgi_catch_stderr" | "fastcgi_connect_timeout" | "fastcgi_hide_header"
  | "fastcgi_ignore_client_abort" | "fastcgi_ignore_headers" | "fastcgi_index"
  | "fastcgi_intercept_errors" | "fastcgi_max_temp_file_size"
  | "fastcgi_next_upstream" | "fastcgi_param" | "fastcgi_pass_header"
  | "fastcgi_pass_request_body" | "fastcgi_pass_request_headers"
  | "fastcgi_read_timeout" | "fastcgi_send_lowat" | "fastcgi_send_timeout"
  | "fastcgi_split_path_info" | "fastcgi_store" | "fastcgi_store_access"
  | "fastcgi_temp_file_write_size" | "fastcgi_temp_path"
  | "fastcgi_upstream_fail_timeout" | "fastcgi_upstream_max_fails" | "flv"
  | "geoip_city" | "geoip_country" | "google_perftools_profiles" | "gzip"
  | "gzip_buffers" | "gzip_comp_level" | "gzip_disable" | "gzip_hash"
  | "gzip_http_version" | "gzip_min_length" | "gzip_no_buffer" | "gzip_proxied"
  | "gzip_static" | "gzip_types" | "gzip_vary" | "gzip_window"
  | "if_modified_since" | "ignore_invalid_headers" | "image_filter"
  | "image_filter_buffer" | "image_filter_jpeg_quality"
  | "image_filter_transparency" | "imap_auth" | "imap_capabilities"
  | "imap_client_buffer" | "index" | "ip_hash" | "keepalive_requests"
  | "keepalive_timeout" | "kqueue_changes" | "kqueue_events"
  | "large_client_header_buffers" | "limit_conn" | "limit_conn_log_level"
  | "limit_rate" | "limit_rate_after" | "limit_req" | "limit_req_log_level"
  | "limit_req_zone" | "limit_zone" | "lingering_time" | "lingering_timeout"
  | "lock_file" | "log_format" | "log_not_found" | "log_subrequest"
  | "map_hash_bucket_size" | "map_hash_max_size" | "master_process"
  | "memcached_bind" | "memcached_buffer_size" | "memcached_connect_timeout"
  | "memcached_next_upstream" | "memcached_read_timeout"
  | "memcached_send_timeout" | "memcached_upstream_fail_timeout"
  | "memcached_upstream_max_fails" | "merge_slashes" | "min_delete_depth"
  | "modern_browser" | "modern_browser_value" | "msie_padding" | "msie_refresh"
  | "multi_accept" | "open_file_cache" | "open_file_cache_errors"
  | "open_file_cache_events" | "open_file_cache_min_uses"
  | "open_file_cache_valid" | "open_log_file_cache" | "output_buffers"
  | "override_charset" | "perl" | "perl_modules" | "perl_require" | "perl_set"
  | "pid" | "pop3_auth" | "pop3_capabilities" | "port_in_redirect"
  | "postpone_gzipping" | "postpone_output" | "protocol" | "proxy"
  | "proxy_bind" | "proxy_buffer" | "proxy_buffer_size" | "proxy_buffering"
  | "proxy_buffers" | "proxy_busy_buffers_size" | "proxy_cache"
  | "proxy_cache_key" | "proxy_cache_methods" | "proxy_cache_min_uses"
  | "proxy_cache_path" | "proxy_cache_use_stale" | "proxy_cache_valid"
  | "proxy_connect_timeout" | "proxy_headers_hash_bucket_size"
  | "proxy_headers_hash_max_size" | "proxy_hide_header"
  | "proxy_ignore_client_abort" | "proxy_ignore_headers"
  | "proxy_intercept_errors" | "proxy_max_temp_file_size" | "proxy_method"
  | "proxy_next_upstream" | "proxy_pass_error_message" | "proxy_pass_header"
  | "proxy_pass_request_body" | "proxy_pass_request_headers"
  | "proxy_read_timeout" | "proxy_redirect" | "proxy_send_lowat"
  | "proxy_send_timeout" | "proxy_set_body" | "proxy_set_header"
  | "proxy_ssl_session_reuse" | "proxy_store" | "proxy_store_access"
  | "proxy_temp_file_write_size" | "proxy_temp_path" | "proxy_timeout"
  | "proxy_upstream_fail_timeout" | "proxy_upstream_max_fails" | "random_index"
  | "read_ahead" | "real_ip_header" | "recursive_error_pages"
  | "request_pool_size" | "reset_timedout_connection" | "resolver"
  | "resolver_timeout" | "rewrite_log" | "rtsig_overflow_events"
  | "rtsig_overflow_test" | "rtsig_overflow_threshold" | "rtsig_signo"
  | "satisfy" | "secure_link_secret" | "send_lowat" | "send_timeout"
  | "sendfile" | "sendfile_max_chunk" | "server_name_in_redirect"
  | "server_names_hash_bucket_size" | "server_names_hash_max_size"
  | "server_tokens" | "set_real_ip_from" | "smtp_auth" | "smtp_capabilities"
  | "smtp_client_buffer" | "smtp_greeting_delay" | "so_keepalive"
  | "source_charset" | "ssi" | "ssi_ignore_recycled_buffers"
  | "ssi_min_file_chunk" | "ssi_silent_errors" | "ssi_types"
  | "ssi_value_length" | "ssl" | "ssl_certificate" | "ssl_certificate_key"
  | "ssl_ciphers" | "ssl_client_certificate" | "ssl_crl" | "ssl_dhparam"
  | "ssl_engine" | "ssl_prefer_server_ciphers" | "ssl_protocols"
  | "ssl_session_cache" | "ssl_session_timeout" | "ssl_verify_client"
  | "ssl_verify_depth" | "starttls" | "stub_status" | "sub_filter"
  | "sub_filter_once" | "sub_filter_types" | "tcp_nodelay" | "tcp_nopush"
  | "thread_stack_size" | "timeout" | "timer_resolution"
  | "types_hash_bucket_size" | "types_hash_max_size" | "underscores_in_headers"
  | "uninitialized_variable_warn" | "use" | "user" | "userid" | "userid_domain"
  | "userid_expires" | "userid_mark" | "userid_name" | "userid_p3p"
  | "userid_path" | "userid_service" | "valid_referers"
  | "variables_hash_bucket_size" | "variables_hash_max_size"
  | "worker_connections" | "worker_cpu_affinity" | "worker_priority"
  | "worker_processes" | "worker_rlimit_core" | "worker_rlimit_nofile"
  | "worker_rlimit_sigpending" | "worker_threads" | "working_directory"
  | "xclient" | "xml_entities" | "xslt_stylesheet" | "xslt_typesdrew@li229-23"
    ->
      Some Keyword
  | "http" | "mail" | "events" | "server" | "types" | "location" | "upstream"
  | "charset_map" | "limit_except" | "if" | "geo" | "map" | "include" | "root"
  | "server_name" | "listen" | "internal" | "proxy_pass" | "memcached_pass"
  | "fastcgi_pass" | "try_files" ->
      Some Control_keyword
  | _ -> None

let max_directive_length = 31
let depth = function Empty -> 0 | Frame { depth; _ } -> depth
let push context parent = Frame { context; parent; depth = depth parent + 1 }
let pop = function Empty -> Empty | Frame { parent; _ } -> parent

let unit_at line limit index =
  if index >= 0 && index < limit then Text.get line index else -1

let ascii = function
  | unit when unit >= 0 && unit <= 0x7f -> Char.chr unit
  | _ -> '\000'

let word = function
  | 0x5f -> true
  | unit ->
      (unit >= 0x30 && unit <= 0x39)
      || (unit >= 0x41 && unit <= 0x5a)
      || (unit >= 0x61 && unit <= 0x7a)

let directive_char unit = unit = 0x24 || word unit
let escaped_word unit = unit = 0x5c || unit = 0x2d || word unit

let rec scan line limit accepts index =
  if accepts (unit_at line limit index) then scan line limit accepts (index + 1)
  else index

let slice_index limit index =
  if index < 0 then max 0 (limit + index) else min limit index

let find_directive line start stop =
  let length = stop - start in
  if length < 2 || length > max_directive_length then None
  else
    match ascii (Text.get line start) with
    | 'a' .. 'z' ->
        directive
          (String.init length (fun i -> ascii (Text.get line (start + i))))
    | _ -> None

let scan_string stream state line limit index quote =
  let rec finish index escaped =
    if index >= limit then (
      if not escaped then state.tokenizer <- Base;
      Stream.set_pos stream index)
    else
      let unit = unit_at line limit index in
      if unit = quote && not escaped then (
        state.tokenizer <- Base;
        Stream.set_pos stream (index + 1))
      else finish (index + 1) ((not escaped) && unit = 0x5c)
  in
  finish index false;
  Quoted

let scan_c_comment stream state line limit index =
  let rec finish index star =
    if index >= limit then Stream.set_pos stream index
    else
      match ascii (unit_at line limit index) with
      | '/' when star ->
          state.tokenizer <- Base;
          Stream.set_pos stream (index + 1)
      | ch -> finish (index + 1) (ch = '*')
  in
  finish index false;
  Comment

let scan_sgml_comment stream state line limit index =
  let rec finish index dashes =
    if index >= limit then Stream.set_pos stream index
    else
      match ascii (unit_at line limit index) with
      | '>' when dashes = 2 ->
          state.tokenizer <- Base;
          Stream.set_pos stream (index + 1)
      | '-' -> finish (index + 1) (min 2 (dashes + 1))
      | _ -> finish (index + 1) 0
  in
  finish index 0;
  Comment

let is_media line start at stop =
  (* Upstream compares the entire token, including any preceding word run. *)
  start = at
  && stop - at = 6
  && ascii (Text.get line (at + 1)) = 'm'
  && ascii (Text.get line (at + 2)) = 'e'
  && ascii (Text.get line (at + 3)) = 'd'
  && ascii (Text.get line (at + 4)) = 'i'
  && ascii (Text.get line (at + 5)) = 'a'

let scan_base stream state line limit index =
  let stop = scan line limit directive_char index in
  let start = slice_index limit (Stream.start stream) in
  match find_directive line start (slice_index limit stop) with
  | Some lexeme ->
      Stream.set_pos stream stop;
      lexeme
  | None -> (
      (* An unrecognized prefix leaves its following code unit in the token.
         The digit case in upstream is unreachable after the word scan. *)
      let after = if stop < limit then stop + 1 else stop in
      let next = ascii (unit_at line limit after) in
      let finish end_ lexeme =
        Stream.set_pos stream end_;
        lexeme
      in
      match ascii (unit_at line limit stop) with
      | '@' ->
          let end_ = scan line limit escaped_word after in
          finish end_
            (if is_media line start stop end_ then Media_directive else Meta)
      | '/' when next = '*' ->
          state.tokenizer <- C_comment;
          scan_c_comment stream state line limit (after + 1)
      | '<' when next = '!' ->
          state.tokenizer <- Sgml_comment;
          scan_sgml_comment stream state line limit (after + 1)
      | ('~' | '|') when next = '=' -> finish (after + 1) Punctuation
      | '"' ->
          state.tokenizer <- Double_quote;
          scan_string stream state line limit after 0x22
      | '\'' ->
          state.tokenizer <- Single_quote;
          scan_string stream state line limit after 0x27
      | '#' -> finish limit Comment
      | '!' ->
          let after_space =
            scan line limit Stream.is_whitespace_code_unit after
          in
          finish (scan line limit word after_space) Keyword
      | '{' -> finish after Open_brace
      | '}' -> finish after Close_brace
      | ';' -> finish after Semicolon
      | '=' | ',' | '.' | '+' | '>' | '*' | '/' | ':' | '[' | ']' ->
          finish after Punctuation
      | _ -> finish (scan line limit escaped_word after) Variable)

let style stack = function
  | Keyword -> Some "keyword"
  | Control_keyword -> Some "controlKeyword"
  | Meta | Media_directive -> Some "meta"
  | Comment -> Some "comment"
  | Quoted -> Some "string"
  | Variable -> (
      match stack with
      | Empty | Frame { context = Media_block; _ } -> Some "tag"
      | Frame { context = Rule; _ } -> Some "number"
      | Frame { context = Block | Media; _ } -> Some "variable")
  | Open_brace | Close_brace | Semicolon | Punctuation -> None

let advance_stack previous lexeme =
  let stack =
    match (previous, lexeme) with
    | Frame { context = Rule; parent; _ }, (Open_brace | Close_brace | Semicolon)
      ->
        parent
    | _ -> previous
  in
  match (lexeme, previous) with
  | Open_brace, Frame { context = Media; parent; _ } -> push Media_block parent
  | Open_brace, _ -> push Block stack
  | Close_brace, _ -> pop stack
  | Media_directive, _ -> push Media stack
  | Comment, _ -> stack
  | _, Frame { context = Block; _ } -> push Rule stack
  | _ -> stack

let token stream state =
  let line = Stream.string stream in
  let limit = Text.length line in
  let index = Stream.pos stream in
  let after_space = scan line limit Stream.is_whitespace_code_unit index in
  if after_space <> index then (
    Stream.set_pos stream after_space;
    None)
  else
    let lexeme =
      match state.tokenizer with
      | Base -> scan_base stream state line limit index
      | C_comment -> scan_c_comment stream state line limit index
      | Sgml_comment -> scan_sgml_comment stream state line limit index
      | Single_quote -> scan_string stream state line limit index 0x27
      | Double_quote -> scan_string stream state line limit index 0x22
    in
    let style = style state.stack lexeme in
    state.stack <- advance_stack state.stack lexeme;
    style

let indent state text_after ~unit_width =
  let levels = depth state.stack in
  let levels =
    if Text.length text_after = 0 || Text.get text_after 0 <> 0x7d then levels
    else
      match state.stack with
      | Frame { context = Rule; _ } -> levels - 2
      | _ -> levels - 1
  in
  Some (levels * unit_width)

let indent_on_input text =
  let length = Text.length text in
  let index = scan text length Stream.is_whitespace_code_unit 0 in
  index = length - 1 && Text.get text index = 0x7d

let nginx =
  Mode.Parser.create ~name:"nginx"
    ~start_state:(fun _ -> { tokenizer = Base; stack = Empty })
    ~copy_state:(fun state ->
      { tokenizer = state.tokenizer; stack = state.stack })
    ~indent
    ~language_data:(Mode.data ~indent_on_input [])
    token
