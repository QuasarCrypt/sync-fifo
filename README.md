# Synchronous FIFO in Verilog

A small first-in, first-out buffer for two blocks that share a clock but do not always transfer data at the same rate. The goal is to buffer those pauses without losing words or changing their order.

## Design

    in_data --> [write at wr_ptr    ring storage    read at rd_ptr] --> out_data
                     ^                                     ^
                   push                                  pop
                     |                                     |
    in_valid + in_ready <-- [occupancy / ready logic] --> out_valid + out_ready

- A transfer happens at a rising edge only when **valid** and **ready** on that interface are both high. Keep the input **valid** and **data** stable until accepted. If the consumer stalls, the FIFO holds the same output word until it is read.
- The write pointer advances on a push; the read pointer advances on a pop. Both explicitly wrap at **DEPTH − 1**, so depth need not be a power of two. The occupancy counter distinguishes full from empty even when both pointers are equal.
- Full allows a push if the same edge also performs a pop. The consumer receives the old head and the new word joins the tail. At depth 1 this replaces the sole word in place.
- Empty has no same-edge bypass: a push can happen while the consumer is ready, but its word is only available after the write edge and can transfer at the following edge. **out_data** is zero when **out_valid** is low.
- **WIDTH** and **DEPTH** must be positive integers. Active-high reset suppresses handshakes while asserted and clears pointers and occupancy on the next rising edge. It does not erase storage.

## Run

Requires Make and Icarus Verilog (iverilog and vvp). GTKWave is optional.

```sh
make test              # Test depth 1, 3, and 8
make build/fifo.vcd    # Record the 3-entry case
gtkwave build/fifo.vcd # Or use: make wave
```

## Verified results

Icarus Verilog 12.0 on Linux. A linear-queue scoreboard checks the handshakes and head word before each sampling edge.

| Depth | Width | Reads checked in order | Accepted writes | Full pop+push edges | Words discarded by reset |
| --- | --- | --- | --- | --- | --- |
| 1 | 8 | 819 | 820 | 550 | 1 |
| 3 | 8 | 950 | 953 | 316 | 3 |
| 8 | 17 | 1,033 | 1,041 | 147 | 8 |

Each case passed the empty and full boundary checks, 64 directed full pop+push edges followed by an ordered drain, 2,000 deterministic traffic slots with stalls, and reset followed by a clean new transfer. Every accepted write was either read and checked or deliberately discarded by reset. In two throwaway RTL copies, the bench detected broken pointer wrap and failure to accept a write during a full pop.

These are RTL simulation results. No FPGA mapping, timing analysis, or hardware test was run. This is a single-clock design with a combinational read path; it is not an asynchronous FIFO or a vendor-specific RAM wrapper.

## Next improvements

For a larger FIFO, try a registered read path and check whether the storage maps to block RAM on the selected FPGA. Add formal checks for occupancy bounds and for data stability while a transfer is stalled. If a zero-latency empty path is needed, add bypass as a separate feature with its own tests.

See [the block-by-block walkthrough](docs/walkthrough.md).

## License

The original RTL, testbench, and documentation in this repository are licensed under the [Apache License 2.0](LICENSE).
