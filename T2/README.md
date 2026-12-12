# T2: AXI4-Lite CSR for the MAC

## Assignment description

Wrap the T1 dot-product engine in a memory-mapped control and status interface using `N=4` by default. Define a register map with addresses or byte offsets for the eight input values, start control, status, and final result, including widths, access permissions, reset values, and bit fields.

Implement a custom memory-mapped interface and controller state machine covering input loading, start, computation, and result availability. Document reset behavior, completion reporting, and behavior for input writes or a new start request while the unit is busy.

The deliverables are integrated RTL, a self-checking testbench, the register map, an FSM description or diagram, and a system block diagram. The testbench must write inputs, start the calculation, check completion, read and verify the result, and test reset and busy behavior.

This exercise wraps the unchanged T1 `mac_unit` in an AXI4-Lite slave. The wrapper defaults to `N=8` and `ACC_W=19`; both are parameters. With the 8-bit AXI address used by the test flow, `N` can range from 1 to 120.

## Register map

All addresses are byte addresses, 32-bit aligned. Byte lane 0 contains the lowest-numbered INT8 lane.

| Address | Register | Access | Description |
| --- | --- | --- | --- |
| `0x00` | CONTROL | W | Writing bit 0 as 1 starts one operation; the start is a pulse. |
| `0x04` | STATUS | R/W | Bit 0 is busy; bit 1 is sticky done. Write bit 1 as 1 to clear done. |
| `0x08` onward | WEIGHTS | R/W | Four signed INT8 weights per 32-bit word. |
| `0x08 + 4*ceil(N/4)` onward | ACTIVATIONS | R/W | Four signed INT8 activations per 32-bit word. |
| `0x08 + 8*ceil(N/4)` | RESULT | R | Signed dot product, sign-extended to 32 bits. |

For `N=8`, weights are at `0x08` and `0x0C`, activations at `0x10` and `0x14`, and result at `0x18`. `WSTRB` controls byte writes; unused lanes in the final word are ignored and read as zero. A start while busy returns `SLVERR`; unaligned or unmapped accesses return `DECERR`; writes to the read-only result return `SLVERR`.

The slave independently captures the AXI write-address and write-data channels, and holds responses until accepted. The wrapper latches the vector registers, pulses `valid_in`, waits for `valid_out`, then updates result and status. Bus setup adds transaction cycles but does not change the MAC core pipeline.

## Simulation

With Vivado on `PATH`, run from the repository root:

```powershell
vivado -mode batch -source T2\sim\run_axi_lite_sim.tcl
```

Optionally override the defaults:

```powershell
vivado -mode batch -source T2\sim\run_axi_lite_sim.tcl -tclargs 8 19
```

The Tcl flow synthesizes the integration and runs the parameterized AXI4-Lite testbench. It tests AW/W arriving in different orders, response backpressure, register packing/readback, byte strobes, signed result handling, sticky status clearing, and error responses. Each timestamped build is placed under `T2/build/` with a `result.txt` report.
