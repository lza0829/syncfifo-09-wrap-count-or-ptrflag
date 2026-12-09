`timescale 1ns/1ps
`include "../rtl/fifo_params.vh"

// Boundary fixture: fill to DEPTH, then feed one extra beat.
//
// Two queues (甲 side 0 / 乙 side 1) run the SAME policy. 甲 gets extra noise
// after the fill so we can prove 乙's own boundary verdict is not串改 by
// 甲's traffic. POLICY=0 (count-top) refuses the extra byte; POLICY=1
// (wrap-pointer) admits it and corrupts the wrap head. The scoreboard and
// full lamp are checked against the tier's own expected story, so the three
// public conclusions cannot disagree.
//
// Scope note: this fixture is only the boundary multi-write beat. Serial
// fill/drain and empty passthrough stay in their own 本题 (tb_sync_fifo /
// tb_level_marks under the original count-top authority).
module tb_boundary;
    // Authority comes from the shared macro, so重打 with a flipped header
    // (or -DFIFO_FULL_POLICY=1) inverts swallow vs refuse for the whole run.
    parameter integer POLICY = `FIFO_FULL_POLICY;

    localparam integer DATA_W = `FIFO_DATA_W;
    localparam integer DEPTH  = `FIFO_DEPTH;
    localparam integer ADDR_W = `FIFO_ADDR_W;
    localparam [DATA_W-1:0] EXTRA = 8'hE7;

    reg                  clk;
    reg                  rst_n;
    reg                  wr_en   [0:1];
    reg                  rd_en   [0:1];
    reg  [DATA_W-1:0]    wr_data [0:1];
    wire [DATA_W-1:0]    rd_data [0:1];
    wire                 full    [0:1];
    wire                 empty   [0:1];
    wire                 almost_full  [0:1];
    wire                 almost_empty [0:1];
    wire [ADDR_W:0]      level   [0:1];

    genvar gi;
    generate
        for (gi = 0; gi < 2; gi = gi + 1) begin : q
            sync_fifo #(
                .DATA_W     (DATA_W),
                .DEPTH      (DEPTH),
                .ADDR_W     (ADDR_W),
                .AF_LEVEL   (`FIFO_AF_LEVEL),
                .AE_LEVEL   (`FIFO_AE_LEVEL),
                .FULL_POLICY(POLICY)
            ) dut (
                .clk          (clk),
                .rst_n        (rst_n),
                .wr_en        (wr_en[gi]),
                .wr_data      (wr_data[gi]),
                .rd_en        (rd_en[gi]),
                .rd_data      (rd_data[gi]),
                .full         (full[gi]),
                .empty        (empty[gi]),
                .almost_full  (almost_full[gi]),
                .almost_empty (almost_empty[gi]),
                .level        (level[gi])
            );
        end
    endgenerate

    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Expected queue contents for the within-depth phase only. The boundary
    // phase deliberately corrupts the wrap tier's head, so it is checked by
    // pinned waveform values instead.
    reg  [DATA_W-1:0] eq  [0:1][0:63];
    integer           eh  [0:1];
    integer           et  [0:1];

    integer err;
    integer within_ok;
    integer indep_ok;
    integer stays_ok;
    integer data_ok;

    reg [DATA_W-1:0] saw0, saw1;

    task automatic both_write(input [DATA_W-1:0] d);
        begin
            @(negedge clk);
            wr_en[0] = 1'b1;
            wr_en[1] = 1'b1;
            wr_data[0] = d;
            wr_data[1] = d;
            @(posedge clk);
            #1;
            wr_en[0] = 1'b0;
            wr_en[1] = 1'b0;
            eq[0][et[0]] = d; et[0] = et[0] + 1;
            eq[1][et[1]] = d; et[1] = et[1] + 1;
        end
    endtask

    task automatic both_read;
        begin
            @(posedge clk);
            #1;
            saw0 = rd_data[0];
            saw1 = rd_data[1];
            rd_en[0] = 1'b1;
            rd_en[1] = 1'b1;
            @(posedge clk);
            #1;
            rd_en[0] = 1'b0;
            rd_en[1] = 1'b0;
            if (saw0 !== eq[0][eh[0]]) begin
                $display("FAIL within pop side=0 got=%h exp=%h", saw0, eq[0][eh[0]]);
                err = err + 1;
            end
            if (saw1 !== eq[1][eh[1]]) begin
                $display("FAIL within pop side=1 got=%h exp=%h", saw1, eq[1][eh[1]]);
                err = err + 1;
            end
            eh[0] = eh[0] + 1;
            eh[1] = eh[1] + 1;
        end
    endtask

    // One write beat on a single side.
    task automatic side_write(input integer s, input [DATA_W-1:0] d);
        begin
            @(negedge clk);
            wr_en[s] = 1'b1;
            wr_data[s] = d;
            @(posedge clk);
            #1;
            wr_en[s] = 1'b0;
        end
    endtask

    // One pop beat on a single side, sampling the readable head first.
    task automatic side_pop(input integer s, output [DATA_W-1:0] got);
        begin
            @(posedge clk);
            #1;
            got = rd_data[s];
            rd_en[s] = 1'b1;
            @(posedge clk);
            #1;
            rd_en[s] = 1'b0;
        end
    endtask

    integer i;
    integer a_noise_level;
    integer b_pre_level, b_pre_full, b_post_level, b_post_full;
    integer b_admit, admit2, level_after_refill, level_after_second_extra;
    reg [DATA_W-1:0] rd_pre, rd_post, pop_data, exp_pop, fill_d;

    initial begin
        err = 0;
        within_ok = 1;
        indep_ok = 0;
        stays_ok = 0;
        data_ok = 0;
        for (i = 0; i < 2; i = i + 1) begin
            wr_en[i] = 0;
            rd_en[i] = 0;
            wr_data[i] = 0;
            eh[i] = 0;
            et[i] = 0;
        end

        rst_n = 0;
        repeat (4) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // ---- fill both queues to DEPTH on identical stimulus ----
        // Serial fill/drain and empty passthrough stay in their own 本题
        // (tb_sync_fifo runs under the original count-top authority); this
        // fixture only needs to reach the boundary to test the extra beat.
        within_ok = 1;
        for (i = 0; i < DEPTH; i = i + 1) begin
            fill_d = i[DATA_W-1:0] + 8'h21;
            both_write(fill_d);
            #1;
            if (level[0] !== i + 1 || level[1] !== i + 1) begin
                $display("FAIL fill tracking i=%0d lvl0=%0d lvl1=%0d", i, level[0], level[1]);
                err = err + 1;
                within_ok = 0;
            end
        end
        #1;
        if (level[0] !== DEPTH || level[1] !== DEPTH) begin
            $display("FAIL fill-to-depth lvl0=%0d lvl1=%0d", level[0], level[1]);
            err = err + 1;
            within_ok = 0;
        end

        // ---- 甲 (side 0) extra noise; 乙 (side 1) must stay untouched ----
        for (i = 0; i < 3; i = i + 1)
            side_write(0, 8'hD0 + i[7:0]);
        for (i = 0; i < 2; i = i + 1)
            side_pop(0, saw0);
        a_noise_level = level[0];

        // 乙's own boundary pre-state, observed after 甲's traffic.
        b_pre_level = level[1];
        b_pre_full  = full[1];
        rd_pre      = rd_data[1];

        // ---- 乙 gets exactly one extra boundary beat ----
        side_write(1, EXTRA);
        b_post_level = level[1];
        b_post_full  = full[1];
        rd_post      = rd_data[1];

        b_admit = b_post_level - b_pre_level;
        if (b_admit != 0 && b_admit != 1) begin
            $display("FAIL boundary moved by %0d levels", b_admit);
            err = err + 1;
        end

        // 甲's traffic must not串改 乙: 乙 still sits at the depth boundary with
        // the boundary lamp this tier must show, and the verdict is the tier's.
        indep_ok = (b_pre_level == DEPTH) &&
                   (b_pre_full == ((POLICY == 0) ? 1 : 0)) &&
                   (b_admit == ((POLICY == 0) ? 0 : 1));

        // 乙 scoreboard: swallow tier overwrote the head with the extra byte;
        // refuse tier keeps the original head.
        exp_pop = b_admit ? EXTRA : eq[1][eh[1]];
        side_pop(1, pop_data);
        if (pop_data !== exp_pop) begin
            $display("FAIL boundary pop got=%h exp=%h", pop_data, exp_pop);
            err = err + 1;
        end else begin
            data_ok = 1;
        end

        // ---- after boundary: pop then write must not re-fork to the other tier
        // Refill the slot just popped, note the level, then feed a second extra
        // beat and require the same admit/refuse verdict.
        side_write(1, 8'h77);
        level_after_refill = level[1];
        side_write(1, EXTRA);
        level_after_second_extra = level[1];
        admit2 = level_after_second_extra - level_after_refill;
        stays_ok = (admit2 == b_admit) &&
                   (level_after_second_extra == ((POLICY == 0) ? DEPTH : DEPTH + 2));

        // ---- pinned waveform -------------------------------------------------
        $display("PIN_BOUNDARY policy=%0d side=B pre_level=%0d pre_full=%0d post_level=%0d post_full=%0d rd_pre=%h rd_post=%h",
                 POLICY, b_pre_level, b_pre_full, b_post_level, b_post_full, rd_pre, rd_post);
        $display("PIN_BOUNDARY policy=%0d side=A pre_level=%0d noise_level=%0d post_level=%0d",
                 POLICY, DEPTH, a_noise_level, level[0]);
        $display("PIN_POP policy=%0d side=B data=%h expected=%h",
                 POLICY, pop_data, exp_pop);

        $display("BOUNDARY_POLICY=%0d", POLICY);
        if (POLICY == 1) $display("BOUNDARY_VERDICT=SWALLOW");
        else             $display("BOUNDARY_VERDICT=REFUSE");
        $display("BOUNDARY_SWALLOW=%0d", (POLICY == 1));
        $display("BOUNDARY_LEVEL_AT_BOUNDARY=%0d", b_post_level);
        $display("BOUNDARY_FULL_AT_BOUNDARY=%0d", b_post_full);
        $display("BOUNDARY_LEVEL_PRE=%0d", b_pre_level);
        $display("BOUNDARY_FULL_PRE=%0d", b_pre_full);
        $display("BOUNDARY_B_ADMIT=%0d", b_admit);
        $display("BOUNDARY_B_POP_DATA=%h", pop_data);
        $display("BOUNDARY_STAYS=%0d", stays_ok);
        $display("BOUNDARY_INDEP=%0d", indep_ok);
        $display("BOUNDARY_DATA_OK=%0d", data_ok);
        $display("BOUNDARY_WITHIN_OK=%0d", within_ok);

        if (err == 0 && within_ok == 1 && indep_ok == 1 && stays_ok == 1 && data_ok == 1)
            $display("BOUNDARY_PASS policy=%0d", POLICY);
        else
            $display("BOUNDARY_FAIL policy=%0d errors=%0d", POLICY, err);
        $finish;
    end
endmodule
