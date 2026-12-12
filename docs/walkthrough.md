# FIFO walkthrough

## 1. Handshakes

A push is **in_valid && in_ready** and a pop is **out_valid && out_ready** at the rising edge. The producer owns in_valid and in_data; the consumer owns out_ready. The queue owns in_ready and out_valid.

This implementation can pass a ready signal backwards from the consumer to the producer when full. If a larger design cannot afford that combinational path, use a different ready policy or add a buffering stage and test its timing. There is no same-edge bypass from input data to output data.

## 2. Storage and pointers

The write pointer names the next free slot when there is room. The read pointer names the oldest queued word when there is data. A push writes the array and advances only the write pointer. A pop advances only the read pointer; it does not erase the old bits. With depth 3, the addresses repeat 0, 1, 2, 0. Natural 2-bit wrap would incorrectly visit address 3 first.

## 3. Occupancy

Only push increases the count. Only pop decreases it. Both or neither leave it unchanged. Equal pointers alone mean either empty or full. For example, after reset both pointers equal 0 and count is 0. After three writes into a depth-3 FIFO, both pointers again equal 0, but count is 3.

## 4. Full and stalled examples

With a full depth-3 FIFO containing A, B, C, suppose the input offers D and the consumer is ready. Before the edge, the consumer sees A. On the edge it takes A and the FIFO writes D into the vacated slot; the new order is B, C, D and the count stays at 3. At depth 1, the reader still gets A and the one slot then contains D. In contrast, if the consumer stalls, no slot is freed and the FIFO keeps A at its output.

The combinational head read makes the old word observable before the edge. A different implementation using synchronous RAM would need an explicit design for its read latency and same-address behavior.

## 5. Reset and verification

Reset clears the count and both pointers, so stale array contents are ignored until written again. It is a logical flush, not a memory wipe.

The testbench uses an independent linear queue: it moves model entries left after each read and appends after each write. This checks order without copying the DUT's wrap logic. It also checks that an empty queue does not expose old data and that the head stays unchanged through a consumer stall. A deterministic test driver holds the same offered word until the FIFO accepts it.

In GTKWave, add **clk**, both valid/ready pairs, **in_data**, **out_data**, and the DUT's **rd_ptr**, **wr_ptr**, and **count**. In the depth-3 run, find the first interval with count at 3. The four blocked input edges are followed by a pop+push on every edge; watch both pointers wrap while count remains at 3.
