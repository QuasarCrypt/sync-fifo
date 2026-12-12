IVERILOG ?= iverilog
VVP ?= vvp
GTKWAVE ?= gtkwave
SOURCES := rtl/sync_fifo.v tb/sync_fifo_tb.v

.PHONY: test wave

test: build/fifo-1.vvp build/fifo-3.vvp build/fifo-8.vvp
	$(VVP) build/fifo-1.vvp
	$(VVP) build/fifo-3.vvp
	$(VVP) build/fifo-8.vvp

build/fifo-8.vvp: W = 17
build/fifo-%.vvp: $(SOURCES) Makefile
	mkdir -p build
	$(IVERILOG) -g2012 -Wall -s sync_fifo_tb -Psync_fifo_tb.D=$* -Psync_fifo_tb.W=$(or $(W),8) -o $@ $(SOURCES)

build/fifo.vcd: build/fifo-3.vvp
	$(VVP) $< +vcd

wave: build/fifo.vcd
	$(GTKWAVE) $<
