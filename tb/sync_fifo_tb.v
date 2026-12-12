`timescale 1ns/1ps

module sync_fifo_tb;
    parameter integer D = 3;
    parameter integer W = 8;
    reg clk = 0;
    always #5 clk = ~clk;

    reg rst = 1, in_valid = 0, out_ready = 0;
    reg [W-1:0] in_data = 0;
    wire in_ready, out_valid;
    wire [W-1:0] out_data;

    sync_fifo #(.WIDTH(W), .DEPTH(D)) dut (
        .clk(clk), .rst(rst), .in_valid(in_valid), .in_ready(in_ready),
        .in_data(in_data), .out_valid(out_valid), .out_ready(out_ready),
        .out_data(out_data)
    );

    // A linear queue that shifts on pop, deliberately not a ring buffer.
    reg [W-1:0] model [0:D-1];
    integer used = 0, cycle = 0, inserted = 0, checked = 0, discarded = 0;
    integer full_swaps = 0, full_blocks = 0, empty_reads = 0, stalled = 0;
    reg last_push = 0;
    reg expected_valid, expected_ready, pop_model;
    integer j;
    always @(posedge clk) begin
        cycle = cycle + 1;
        last_push = 0;
        if (rst) begin
            if (in_ready !== 1'b0 || out_valid !== 1'b0 || out_data !== {W{1'b0}})
                $fatal(1, "Cycle %0d: handshake or data exposed during reset", cycle);
            discarded = discarded + used;
            used = 0;
        end else begin
            expected_valid = (used != 0);
            pop_model = expected_valid && out_ready;
            expected_ready = (used < D) || pop_model;
            last_push = in_valid && expected_ready;

            if (out_valid !== expected_valid || in_ready !== expected_ready)
                $fatal(1, "Cycle %0d: ready/valid got %b/%b expected %b/%b, used=%0d",
                    cycle, in_ready, out_valid, expected_ready, expected_valid, used);
            if (expected_valid && out_data !== model[0])
                $fatal(1, "Cycle %0d: head got %h expected %h", cycle, out_data, model[0]);
            if (!expected_valid && out_data !== {W{1'b0}})
                $fatal(1, "Cycle %0d: stale data with empty output", cycle);

            if (used == D && last_push && pop_model) full_swaps = full_swaps + 1;
            if (used == D && in_valid && !out_ready) full_blocks = full_blocks + 1;
            if (used == 0 && out_ready) empty_reads = empty_reads + 1;
            if (expected_valid && !out_ready) stalled = stalled + 1;

            if (pop_model) begin
                for (j = 0; j < used-1; j = j + 1)
                    model[j] = model[j+1];
                used = used - 1;
                checked = checked + 1;
            end
            if (last_push) begin
                model[used] = in_data;
                used = used + 1;
                inserted = inserted + 1;
            end
        end
    end

    // Calls enter and leave on falling edges, away from the sampling edge.
    task step;
        input send, take;
        input [W-1:0] word;
        begin
            in_valid = send;
            out_ready = take;
            in_data = word;
            @(negedge clk);
        end
    endtask

    function [31:0] next_seed;
        input [31:0] seed;
        reg [31:0] x;
        begin
            x = seed ^ (seed << 13);
            x = x ^ (x >> 17);
            next_seed = x ^ (x << 5);
        end
    endfunction

    integer i;
    integer old_checked, old_swaps, old_blocks;
    reg [31:0] rng = 32'h8D26E950;
    reg pending = 0;
    reg [W-1:0] pending_data = 0;

    initial begin
        #100000;
        $fatal(1, "Simulation timed out");
    end

    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("build/fifo.vcd");
            $dumpvars(0, sync_fifo_tb);
        end

        repeat (2) @(negedge clk);
        rst = 0;
        step(0, 1, 0);       // Read request on empty: nothing transfers.
        step(1, 1, 'hA6);    // Empty path accepts write but does not bypass.
        if (checked != 0 || inserted != 1)
            $fatal(1, "Empty FIFO bypassed");
        step(0, 1, 0);
        if (checked != 1 || used != 0)
            $fatal(1, "First word did not emerge on the next edge");
        $display("PASS empty: no underflow, no same-edge bypass");

        for (i = 0; i < D; i = i + 1) step(1, 0, i + 'h30);
        old_checked = checked; old_swaps = full_swaps; old_blocks = full_blocks;
        repeat (4) step(1, 0, 'hF3);
        step(1, 1, 'hF3);   // The held input is accepted on the first pop.
        for (i = 1; i < 64; i = i + 1) step(1, 1, i + 'h80);
        if (checked - old_checked != 64 || full_swaps - old_swaps != 64 ||
            full_blocks - old_blocks != 4 || used != D)
            $fatal(1, "Full replacement counts incorrect");
        repeat (D+1) step(0, 1, 0);
        if (used != 0) $fatal(1, "Directed drain incomplete");
        $display("PASS full: 4 blocked writes, 64 full pop+push swaps, ordered drain");

        // While stalled, preserve the same valid word until it is accepted.
        for (i = 0; i < 2000; i = i + 1) begin
            rng = next_seed(rng);
            if (!pending && rng[3]) begin
                rng = next_seed(rng);
                pending_data = rng;
                pending = 1;
            end
            step(pending, rng[7], pending_data);
            if (last_push) pending = 0;
        end
        if (pending) step(1, 1, pending_data);
        repeat (D+1) step(0, 1, 0);
        if (used != 0 || inserted != checked)
            $fatal(1, "Random traffic lost data");
        $display("PASS traffic: 2000 deterministic slots with backpressure and final drain");

        for (i = 0; i < D; i = i + 1) step(1, 0, i + 'h50);
        rst = 1;
        step(1, 1, 'hEE);   // Reset wins even with both interfaces requesting.
        rst = 0;
        step(0, 1, 0);      // Old data must not reappear.
        step(1, 0, 'hD3);
        step(0, 1, 0);
        step(0, 1, 0);
        if (used != 0 || inserted != checked + discarded || discarded != D)
            $fatal(1, "Reset accounting mismatch");
        $display("PASS reset: discarded %0d queued words, new word passed", discarded);
        $display("ALL CHECKS PASSED D=%0d W=%0d: reads=%0d writes=%0d full_swaps=%0d full_blocks=%0d empty_reads=%0d stalled_output=%0d",
                 D, W, checked, inserted, full_swaps, full_blocks, empty_reads, stalled);
        $finish;
    end
endmodule
