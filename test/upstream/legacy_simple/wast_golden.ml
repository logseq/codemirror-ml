(* Captured from Legacy Modes 6.5.5 with Streamparser 6.0.0. *)
open Legacy_fixture

let lines =
  [
    {
      input = "(module";
      indents = [ ("", Some 0); (")", Some 0); ("))", Some 0) ];
      tokens = [ (0, 1, None); (1, 7, Some "keyword") ];
    };
    {
      input = "\009(func $hello (param i32) (result funcref)";
      indents = [ ("", Some 2); ("))", Some 0) ];
      tokens =
        [
          (0, 1, None);
          (1, 2, None);
          (2, 6, Some "keyword");
          (6, 7, None);
          (7, 13, Some "variable");
          (13, 14, None);
          (14, 15, None);
          (15, 20, Some "keyword");
          (20, 21, None);
          (21, 24, Some "atom");
          (24, 25, None);
          (25, 26, None);
          (26, 27, None);
          (27, 33, Some "keyword");
          (33, 34, None);
          (34, 41, Some "atom");
          (41, 42, None);
        ];
    };
    {
      input =
        "block br_if br_on_func call_indirect return_call_ref table.copy \
         global.get local.tee";
      indents = [];
      tokens =
        [
          (0, 5, Some "keyword");
          (5, 6, None);
          (6, 11, Some "keyword");
          (11, 12, None);
          (12, 22, Some "keyword");
          (22, 23, None);
          (23, 36, Some "keyword");
          (36, 37, None);
          (37, 52, Some "keyword");
          (52, 53, None);
          (53, 63, Some "keyword");
          (63, 64, None);
          (64, 74, Some "keyword");
          (74, 75, None);
          (75, 84, Some "keyword");
        ];
    };
    {
      input =
        "i64.store32 i32.load16_s f64.const i32.eqz f32.nearest \
         i64.extend_s_i32";
      indents = [];
      tokens =
        [
          (0, 11, Some "keyword");
          (11, 12, None);
          (12, 24, Some "keyword");
          (24, 25, None);
          (25, 34, Some "keyword");
          (34, 35, None);
          (35, 42, Some "keyword");
          (42, 43, None);
          (43, 54, Some "keyword");
          (54, 55, None);
          (55, 71, Some "keyword");
        ];
    };
    {
      input =
        "memory.atomic.wait64 i64.atomic.rmw32.xchg_u i64Xatomic.load32_u \
         i32.atomic.store16";
      indents = [];
      tokens =
        [
          (0, 20, Some "keyword");
          (20, 21, None);
          (21, 44, Some "keyword");
          (44, 45, None);
          (45, 64, Some "keyword");
          (64, 65, None);
          (65, 83, Some "keyword");
        ];
    };
    {
      input =
        "v128.load8x8_s v128.const v128Xconst i8x16.mul i16x8.mul \
         f64x2.promote_low_f32x4";
      indents = [];
      tokens =
        [
          (0, 14, Some "keyword");
          (14, 15, None);
          (15, 25, Some "keyword");
          (25, 26, None);
          (26, 36, Some "keyword");
          (36, 37, None);
          (37, 38, None);
          (38, 39, None);
          (39, 40, None);
          (40, 41, None);
          (41, 42, None);
          (42, 43, None);
          (43, 44, None);
          (44, 45, None);
          (45, 46, None);
          (46, 47, None);
          (47, 56, Some "keyword");
          (56, 57, None);
          (57, 80, Some "keyword");
        ];
    };
    {
      input =
        "any anyref array.len struct.set field ref.cast i31.get_u null rtt.sub \
         externref";
      indents = [];
      tokens =
        [
          (0, 3, Some "keyword");
          (3, 4, None);
          (4, 10, Some "atom");
          (10, 11, None);
          (11, 20, Some "keyword");
          (20, 21, None);
          (21, 31, Some "keyword");
          (31, 32, None);
          (32, 37, Some "keyword");
          (37, 38, None);
          (38, 46, Some "keyword");
          (46, 47, None);
          (47, 56, Some "keyword");
          (56, 57, None);
          (57, 61, Some "keyword");
          (61, 62, None);
          (62, 69, Some "keyword");
          (69, 70, None);
          (70, 79, Some "atom");
        ];
    };
    {
      input = "$a+b/c \":\240\159\152\128\\0A\\\"\"";
      indents = [];
      tokens = [ (0, 6, Some "variable"); (6, 7, None); (7, 17, Some "string") ];
    };
    {
      input = ";; a line comment";
      indents = [];
      tokens = [ (0, 17, Some "comment") ];
    };
    {
      input = "(; first nested (; opening";
      indents = [];
      tokens = [ (0, 2, Some "comment"); (2, 26, Some "comment") ];
    };
    { input = ""; indents = []; tokens = [] };
    { input = ";)"; indents = []; tokens = [ (0, 2, Some "comment") ] };
    {
      input = "42 i32 0xFF";
      indents = [];
      tokens =
        [
          (0, 1, None);
          (1, 2, None);
          (2, 3, None);
          (3, 6, Some "atom");
          (6, 7, None);
          (7, 8, None);
          (8, 9, None);
          (9, 10, None);
          (10, 11, None);
        ];
    };
    {
      input = "  )";
      indents =
        [ ("", Some 6); (")", Some 2); ("))", Some 0); (" ) )", Some 6) ];
      tokens = [ (0, 1, None); (1, 2, None); (2, 3, None) ];
    };
    {
      input = ")";
      indents = [ ("", Some 2); (")", Some 0) ];
      tokens = [ (0, 1, None) ];
    };
  ]
