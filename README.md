# SystemVerilog Hardware Design

## Junior Scientist Interview Assignment

This repository presents a two-part SystemVerilog hardware-design assignment.
T1 implements a pipelined dot-product MAC that multiplies signed INT8 weights
and activations across four lanes and accumulates the products into an 18-bit
signed result. T2 integrates that MAC into a CPU-accessible memory-mapped
peripheral with input, control, status, and result registers. Both projects
include Vivado integration and self-checking simulation testbenches.



## Tasks

- [T1 — Pipelined MAC dot-product unit](T1/README.md)
- [T2 — Memory-Mapped Interface](T2/README.md)


## Open the projects in Vivado

| Project | Vivado project file | Default simulation top |
|---|---|---|
| T1 | `T1/T1_MAC_unit/T1_MAC_unit.xpr` | `mac_unit_tb_maxthroughput` |
| T2 | `T2/T2_CSR_MAC_unit/T2_CSR_MAC_unit.xpr` | `mac_peripheral_tb` |

Select a different simulation top in Simulation Sources to run another
testbench. Vivado-generated build products are excluded by `.gitignore`.

