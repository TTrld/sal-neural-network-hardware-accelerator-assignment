# SystemVerilog Hardware Design

## Junior Scientist Interview Assignment

This repository presents a two-part SystemVerilog hardware-design assignment.
T1 implements a pipelined dot-product MAC that multiplies signed INT8 weights
and activations across four lanes and accumulates the products into an 18-bit
signed result. T2 integrates that MAC into a CPU-accessible memory-mapped
peripheral with input, control, status, and result registers. Both projects
include Vivado integration and self-checking simulation testbenches.

| Project | Focus | Highlights |
|---|---|---|
| [T1 — Pipelined MAC](T1/README.md) | Parameterized signed dot-product engine | Pipelined multipliers and adder tree; 18-bit result for `N = 4`; functional and back-to-back throughput tests. |
| [T2 — CSR MAC Peripheral](T2/README.md) | Memory-mapped integration of the T1 MAC | Register map, zero-wait-state bus, IDLE/COMPUTE/DONE controller, busy protection, and reset-abort verification. |

## Open the projects in Vivado

| Project | Vivado project file | Default simulation top |
|---|---|---|
| T1 | `T1/T1_MAC_unit/T1_MAC_unit.xpr` | `mac_unit_tb_maxthroughput` |
| T2 | `T2/T2_CSR_MAC_unit/T2_CSR_MAC_unit.xpr` | `mac_peripheral_tb` |

Select a different simulation top in Simulation Sources to run another
testbench. Vivado-generated build products are excluded by `.gitignore`.

