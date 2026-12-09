// Occupancy thresholds: almost-full / almost-empty from live level.
//
// The full and empty lamps are not derived here: they follow the same
// authority as write admission (see fifo_ptr FULL_POLICY), so the lamp and
// the scoreboard can never disagree about the boundary beat.
module fifo_flags #(
    parameter integer ADDR_W   = 4,
    parameter integer DEPTH    = 16,
    parameter integer AF_LEVEL = 12,
    parameter integer AE_LEVEL = 4
) (
    input  wire [ADDR_W:0] level,
    output wire            almost_full,
    output wire            almost_empty
);
    assign almost_full  = (level >= AF_LEVEL[ADDR_W:0]);
    assign almost_empty = (level <= AE_LEVEL[ADDR_W:0]);
endmodule
