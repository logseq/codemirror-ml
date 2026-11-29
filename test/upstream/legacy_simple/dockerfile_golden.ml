(* Captured from Legacy Modes 6.5.5 with Streamparser 6.0.0. *)
open Legacy_fixture

let lines =
  [
    {
      input = "  # syntax=docker/dockerfile:1";
      indents = [ ("", None); ("}", None); ("FROM", None) ];
      tokens = [ (0, 30, Some "comment") ];
    };
    {
      input = "FrOm python:3 AS build";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 4, Some "keyword");
          (4, 14, None);
          (14, 16, Some "keyword");
          (16, 17, None);
          (17, 18, None);
          (18, 19, None);
          (19, 20, None);
          (20, 21, None);
          (21, 22, None);
        ];
    };
    {
      input = "FROM # wrong";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 4, Some "keyword");
          (4, 5, None);
          (5, 12, Some "error");
        ];
    };
    {
      input = "FROM";
      indents = [];
      tokens = [ (0, 0, None); (0, 4, Some "keyword") ];
    };
    {
      input = "FROM alpine:latest";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 0, None);
          (0, 4, Some "keyword");
          (4, 4, None);
          (4, 5, None);
          (5, 6, None);
          (6, 7, None);
          (7, 8, None);
          (8, 9, None);
          (9, 10, None);
          (10, 11, None);
          (11, 12, None);
          (12, 13, None);
          (13, 14, None);
          (14, 15, None);
          (15, 16, None);
          (16, 17, None);
          (17, 18, None);
        ];
    };
    {
      input = "RUN";
      indents = [];
      tokens = [ (0, 0, None); (0, 3, Some "keyword") ];
    };
    {
      input = " workdir  # unexpected";
      indents = [];
      tokens =
        [
          (0, 1, None);
          (1, 8, Some "keyword");
          (8, 10, None);
          (10, 22, Some "error");
        ];
    };
    {
      input = "COPY src dest # inline";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 4, Some "keyword");
          (4, 5, None);
          (5, 14, None);
          (14, 14, None);
          (14, 15, None);
          (15, 16, None);
          (16, 17, None);
          (17, 18, None);
          (18, 19, None);
          (19, 20, None);
          (20, 21, None);
          (21, 22, None);
        ];
    };
    {
      input = "RUN [\"echo\", \"hello\\\" world\", \"\240\159\152\128\"]";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 3, Some "keyword");
          (3, 5, None);
          (5, 11, Some "string");
          (11, 12, None);
          (12, 13, None);
          (13, 28, Some "string");
          (28, 29, None);
          (29, 30, None);
          (30, 34, Some "string");
          (34, 35, None);
        ];
    };
    {
      input = "SHELL [\"sh\", \"-c\"]";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 5, Some "keyword");
          (5, 7, None);
          (7, 11, Some "string");
          (11, 12, None);
          (12, 13, None);
          (13, 17, Some "string");
          (17, 18, None);
        ];
    };
    {
      input = "EXPOSE 8080 80/tcp";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 6, Some "keyword");
          (6, 7, None);
          (7, 11, Some "number");
          (11, 12, None);
          (12, 14, Some "number");
          (14, 18, None);
        ];
    };
    {
      input = "EXPOSE 443";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 6, Some "keyword");
          (6, 7, None);
          (7, 10, Some "number");
        ];
    };
    {
      input = "EXPOSE foo";
      indents = [];
      tokens =
        [ (0, 0, None); (0, 6, Some "keyword"); (6, 7, None); (7, 10, None) ];
    };
    {
      input = "RUN echo \\";
      indents = [];
      tokens =
        [ (0, 0, None); (0, 3, Some "keyword"); (3, 4, None); (4, 10, None) ];
    };
    {
      input = "  # retained continuation";
      indents = [];
      tokens = [ (0, 25, Some "comment") ];
    };
    {
      input = "  \"world\" then 'ok' end";
      indents = [];
      tokens =
        [
          (0, 2, None);
          (2, 3, Some "string");
          (3, 4, Some "string");
          (4, 5, Some "string");
          (5, 6, Some "string");
          (6, 7, Some "string");
          (7, 8, Some "string");
          (8, 9, Some "string");
          (9, 15, None);
          (15, 16, Some "string");
          (16, 17, Some "string");
          (17, 18, Some "string");
          (18, 19, Some "string");
          (19, 23, None);
        ];
    };
    {
      input = "ARG MY_VAR=`";
      indents = [];
      tokens =
        [ (0, 0, None); (0, 3, Some "keyword"); (3, 4, None); (4, 12, None) ];
    };
    { input = ""; indents = []; tokens = [] };
    { input = "  still part of arg"; indents = []; tokens = [ (0, 19, None) ] };
    {
      input = "CMD \"unfinished";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 3, Some "keyword");
          (3, 4, None);
          (4, 15, Some "string");
        ];
    };
    {
      input = "LABEL user='long value'";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 5, Some "keyword");
          (5, 6, None);
          (6, 11, None);
          (11, 23, Some "string");
        ];
    };
    {
      input = "ENTRYPOINT   [ \"x\"";
      indents = [];
      tokens =
        [
          (0, 0, None);
          (0, 10, Some "keyword");
          (10, 14, None);
          (14, 15, None);
          (15, 18, Some "string");
        ];
    };
    {
      input = "  , \"y\" ]";
      indents = [];
      tokens =
        [
          (0, 1, None);
          (1, 2, None);
          (2, 3, None);
          (3, 4, None);
          (4, 7, Some "string");
          (7, 8, None);
          (8, 9, None);
        ];
    };
    {
      input = "not an instruction";
      indents = [];
      tokens =
        [
          (0, 1, None);
          (1, 2, None);
          (2, 3, None);
          (3, 4, None);
          (4, 5, None);
          (5, 6, None);
          (6, 7, None);
          (7, 8, None);
          (8, 9, None);
          (9, 10, None);
          (10, 11, None);
          (11, 12, None);
          (12, 13, None);
          (13, 14, None);
          (14, 15, None);
          (15, 16, None);
          (16, 17, None);
          (17, 18, None);
        ];
    };
    {
      input = "ONBUILD RUN echo hi";
      indents = [];
      tokens =
        [ (0, 0, None); (0, 7, Some "keyword"); (7, 8, None); (8, 19, None) ];
    };
    {
      input = "USER root";
      indents = [ ("", None); ("}", None); ("RUN", None) ];
      tokens =
        [ (0, 0, None); (0, 4, Some "keyword"); (4, 5, None); (5, 9, None) ];
    };
  ]
