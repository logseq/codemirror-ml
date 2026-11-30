let wall_clock_ms () = floor (Unix.gettimeofday () *. 1_000.)

module Clock = Clock
module Geometry = Geometry
module Input = Input
module Surface = Surface
module Host = Host
module Editor_host = Editor_host
module Editor_panel = Editor_panel
module Editor_render = Editor_render
module Fake_host = Fake_host
module Layout_shaper = Layout_shaper
module Retained_host = Retained_host
module Textarea_host = Textarea_host
