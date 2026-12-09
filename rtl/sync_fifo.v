// Top-level synchronous queue: storage + pointers + occupancy lamps.
//
// FULL_POLICY selects the authority that rules the depth boundary:
//   0 = count-top   (water level hits the top => refuse the extra write)
//   1 = wrap-pointer (wrapped pointer compare rules => boundary extra write
//                     is admitted and disturbs the wrap state)
// full/empty and write admission come from the same unit, so the lamp and
// the scoreboard always tell the same boundary story.
`include "fifo_params.vh"

module sync_fifo #(
    parameter integer DATA_W      = `FIFO_DATA_W,
    parameter integer DEPTH       = `FIFO_DEPTH,
    parameter integer ADDR_W      = `FIFO_ADDR_W,
    parameter integer AF_LEVEL    = `FIFO_AF_LEVEL,
    parameter integer AE_LEVEL    = `FIFO_AE_LEVEL,
    parameter integer FULL_POLICY = `FIFO_FULL_POLICY
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 wr_en,
    input  wire [DATA_W-1:0]    wr_data,
    input  wire                 rd_en,
    output wire [DATA_W-1:0]    rd_data,
    output wire                 full,
    output wire                 empty,
    output wire                 almost_full,
    output wire                 almost_empty,
    output wire [ADDR_W:0]      level
);
    wire [ADDR_W:0]   wptr;
    wire [ADDR_W:0]   rptr;
    wire              we;
    wire              ptr_full;
    wire              ptr_empty;

    assign we = wr_en & ~ptr_full;

    fifo_ptr #(
        .DEPTH      (DEPTH),
        .ADDR_W     (ADDR_W),
        .FULL_POLICY(FULL_POLICY)
    ) u_ptr (
        .clk   (clk),
        .rst_n (rst_n),
        .push  (wr_en),
        .pop   (rd_en),
        .wptr  (wptr),
        .rptr  (rptr),
        .count (level),
        .full  (ptr_full),
        .empty (ptr_empty)
    );

    fifo_mem #(
        .DATA_W(DATA_W),
        .DEPTH (DEPTH),
        .ADDR_W(ADDR_W)
    ) u_mem (
        .clk   (clk),
        .we    (we),
        .waddr (wptr[ADDR_W-1:0]),
        .wdata (wr_data),
        .raddr (rptr[ADDR_W-1:0]),
        .rdata (rd_data)
    );

    assign full  = ptr_full;
    assign empty = ptr_empty;

    fifo_flags #(
        .ADDR_W  (ADDR_W),
        .DEPTH   (DEPTH),
        .AF_LEVEL(AF_LEVEL),
        .AE_LEVEL(AE_LEVEL)
    ) u_flags (
        .level        (level),
        .almost_full  (almost_full),
        .almost_empty (almost_empty)
    );
endmodule
