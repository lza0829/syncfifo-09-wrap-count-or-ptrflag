// Binary write/read pointers and occupancy count for a sync queue.
//
// FULL_POLICY picks which authority owns the depth boundary:
//   0 = count-top (水位到顶就拒): full is count==DEPTH, so the extra write
//       at the boundary is refused and the wrap state stays intact.
//   1 = wrap-pointer (绕回满判据): full comes from the wrapped write-pointer
//       compare (next write pointer == read pointer). The boundary beat is
//       therefore not decided by count==DEPTH alone; the extra byte is
//       admitted and the wrap state is disturbed (count runs past DEPTH).
module fifo_ptr #(
    parameter integer DEPTH       = 16,
    parameter integer ADDR_W      = 4,
    parameter integer FULL_POLICY = 0
) (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 push,
    input  wire                 pop,
    output reg  [ADDR_W:0]      wptr,
    output reg  [ADDR_W:0]      rptr,
    output reg  [ADDR_W:0]      count,
    output wire                 full,
    output wire                 empty
);
    wire [ADDR_W:0] wptr_next = wptr + {{ADDR_W{1'b0}}, 1'b1};

    wire full_ct   = (count == DEPTH[ADDR_W:0]);
    wire full_ptr  = (wptr_next == rptr);
    wire empty_ct  = (count == {(ADDR_W+1){1'b0}});
    wire empty_ptr = (wptr == rptr);
    wire use_ptr   = (FULL_POLICY != 0);

    assign full  = use_ptr ? full_ptr  : full_ct;
    assign empty = use_ptr ? empty_ptr : empty_ct;

    wire do_push = push & ~full;
    wire do_pop  = pop  & ~empty;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wptr  <= {(ADDR_W+1){1'b0}};
            rptr  <= {(ADDR_W+1){1'b0}};
            count <= {(ADDR_W+1){1'b0}};
        end else begin
            if (do_push)
                wptr <= wptr_next;
            if (do_pop)
                rptr <= rptr + {{ADDR_W{1'b0}}, 1'b1};

            case ({do_push, do_pop})
                2'b10: count <= count + {{ADDR_W{1'b0}}, 1'b1};
                2'b01: count <= count - {{ADDR_W{1'b0}}, 1'b1};
                default: count <= count;
            endcase
        end
    end
endmodule
