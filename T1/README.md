# T1 — Pipelined MAC Unit

## Assignment description

Design and implement a parameterized dot-product engine for signed 8-bit weights and activations. The vector length `N` is a compile-time parameter with a default of 4. The result must use enough signed accumulator width to prevent overflow for the chosen configuration. The implementation must be pipelined for high clock frequency, with the clock, synchronous reset, input/output control signals, stage latency, and throughput documented.

The deliverables are RTL, a self-checking testbench covering valid dot products, mixed signs, zeros, and extreme INT8 values, and a brief explanation of the pipeline stages.

## Overview

# 4-Element Pipelined MAC

T1 implements a parameterized signed dot-product engine for INT8 weights and activations:

```text
dot_product = sum(weights[i] * activations[i]) for i = 0 .. N-1
```

## Block Diagram

```mermaid
flowchart TB
    subgraph INPUT["INPUT INTERFACE"]
        W["Weights<br/>W0, W1, W2, W3"]
        A["Activations<br/>A0, A1, A2, A3"]
        CTRL["Control signals<br/>valid_in · clk · rst_n"]
    end

    subgraph S1["STAGE 1 — MULTIPLICATION"]
        M0["Multiplier 0<br/>W0 × A0<br/>Signed 8 × 8<br/>16-bit result"]
        M1["Multiplier 1<br/>W1 × A1<br/>Signed 8 × 8<br/>16-bit result"]
        M2["Multiplier 2<br/>W2 × A2<br/>Signed 8 × 8<br/>16-bit result"]
        M3["Multiplier 3<br/>W3 × A3<br/>Signed 8 × 8<br/>16-bit result"]
        REG1[["Pipeline registers<br/>4 × 16-bit products"]]

        M0 --> REG1
        M1 --> REG1
        M2 --> REG1
        M3 --> REG1
    end

    subgraph S2["STAGE 2 — PARTIAL SUMS"]
        ADD0["Adder 1<br/>P0 + P1<br/>18-bit result"]
        ADD1["Adder 2<br/>P2 + P3<br/>18-bit result"]
        REG2[["Pipeline registers<br/>2 × 18-bit partial sums"]]

        ADD0 --> REG2
        ADD1 --> REG2
    end

    subgraph S3["STAGE 3 — FINAL ACCUMULATION"]
        ADD2["Final adder<br/>(P0 + P1) + (P2 + P3)<br/>18-bit signed result"]
        REG3[["Output register<br/>18-bit signed result"]]
        OUT["dot_product<br/>18-bit signed output"]
        VALID["valid_out"]

        ADD2 --> REG3
        REG3 --> OUT
        REG3 --> VALID
    end

    W --> M0
    W --> M1
    W --> M2
    W --> M3
    A --> M0
    A --> M1
    A --> M2
    A --> M3
    REG1 --> ADD0
    REG1 --> ADD1
    REG2 --> ADD2

    CTRL -.-> REG1
    CTRL -.-> REG2
    CTRL -.-> REG3

    classDef multiplier fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef adder fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef register fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef output fill:#f3e8ff,stroke:#9333ea,color:#581c87

    class M0,M1,M2,M3 multiplier
    class ADD0,ADD1,ADD2 adder
    class REG1,REG2,REG3 register
    class OUT,VALID output
```

## Pipeline characteristics and data flow

<table>
<tr>
<td valign="top">

| Parameter | Value |
|---|---|
| Vector length | 4 |
| Input data | Signed INT8 |
| Number of multipliers | 4 |
| Number of adders | 3 |
| Product width | 16 bits |
| Accumulator width | 18 bits |
| Registered stages | 3 |
| Pipeline latency | 2 clock periods from input sampling edge |
| Maximum throughput | 1 result per clock cycle |

</td>
<td valign="top">

1. **Stage 1:** Four multiplications are performed in parallel. Their 16-bit signed results are registered.
2. **Stage 2:** Two parallel adders calculate partial sums. Both results are registered as 18-bit signed values.
3. **Stage 3:** The final adder combines the partial sums. The 18-bit result is registered and `valid_out` indicates that it is valid.

</td>
</tr>
</table>

## Throughput

Once the pipeline is full, a new input vector can be accepted every clock cycle.

At a 100 MHz clock frequency:

**Throughput = 100 × 10⁶ results/s**

The pipeline can therefore produce **100 million dot products per second**, assuming timing closure at 100 MHz.

## RTL

| File | Purpose |
|---|---|
| `T1_MAC_unit/T1_MAC_unit.srcs/sources_1/new/mac_unit.sv` | Parameterized RTL implementation |
| `T1_MAC_unit/T1_MAC_unit.srcs/sources_1/new/mac_unit_tb.sv` | Directed self-checking testbench |
| `T1_MAC_unit/T1_MAC_unit.srcs/sim_1/new/mac_unit_tb_maxthroughput.sv` | Maximum-throughput pipeline testbench |

### Maximum-throughput test

Set `mac_unit_tb_maxthroughput.sv` as the Vivado simulation top to verify back-to-back operation. The test sends 20 transactions on consecutive rising-edge clock periods using a 100 MHz clock. An independent reference calculation queues each expected dot product, then a scoreboard compares every `valid_out` result in order.

The test also reports the 10 ns input interval and the theoretical 100 million results-per-second throughput. A result for every transaction and no scoreboard errors indicates that the pipeline sustains one accepted input and one valid result per clock cycle.

## Pipeline

1. **Multiplication stage:** signed 8-bit lanes are multiplied in parallel and the 16-bit products are registered.
2. **Adder-tree stages:** a balanced adder tree combines pairs of values. Each tree level is a pipeline stage.
3. **Valid pipeline:** `valid_in` follows the same latency as the data.

For the default `N=4`, the pipeline has two adder levels, and `valid_out` asserts two rising edges after the corresponding input is accepted. The unit accepts one valid vector per clock and is reset by synchronous active-low `rst_n`.

## Vivado project

Open `T1_MAC_unit/T1_MAC_unit.xpr` in Vivado. Set the desired testbench as the simulation top and run behavioral simulation.

The RTL interface is:

- `clk`: rising-edge clock
- `rst_n`: synchronous active-low reset
- `valid_in`: input vector valid
- `weights[N-1:0][7:0]`: signed weights
- `activations[N-1:0][7:0]`: signed activations
- `valid_out`: output result valid
- `dot_product[ACC_W-1:0]`: signed dot product

## Vivado synthesis and RTL comparison

`python/run_mac_flow.py` creates an isolated build, generates seeded vectors, runs synthesis and behavioral simulation, and compares each RTL cycle with the Python model.

### Synthesize a custom vector length without simulation

From the repository root, run the synthesis-only Tcl script with Vivado in batch mode. For example, to synthesize eight lanes:

```powershell
vivado -mode batch -source T1\python\vivado_synth_custom.tcl -tclargs 8
```

`ACC_W` defaults to `16 + ceil(log2(N))`. To specify a wider accumulator, pass it as the optional second argument:

```powershell
vivado -mode batch -source T1\python\vivado_synth_custom.tcl -tclargs 8 20
```

The script synthesizes the MAC RTL without running a testbench or behavioral simulation. It writes the synthesized Verilog netlist, utilization report, Vivado project, and logs to a timestamped directory under `T1/python/build/`, which is excluded from Git.

From `T1\python`, run:

```powershell
.\.venv\bin\python.exe .\run_mac_flow.py --n 4 --tests 100 --seed 42
```

Useful arguments:

```text
--n           Number of vector lanes
--acc-width   Accumulator width; defaults to 16 + ceil(log2(N))
--tests       Number of random input cycles
--seed        Repeatable random-vector seed
--vivado      Path to vivado.bat or the Vivado executable
```

Vivado must be on `PATH`, or set `VIVADO` to the executable path. Generated output is written under `python/build/` and is excluded from Git.
