# T1 — Pipelined MAC Unit

## Assignment description

Design and implement a parameterized dot-product engine for signed 8-bit weights and activations. The vector length `N` is a compile-time parameter with a default of 4. The result must use enough signed accumulator width to prevent overflow for the chosen configuration. The implementation must be pipelined for high clock frequency, with the clock, synchronous reset, input/output control signals, stage latency, and throughput documented.

The deliverables are RTL, a self-checking testbench covering valid dot products, mixed signs, zeros, and extreme INT8 values, and a brief explanation of the pipeline stages.

## 4-Element Pipelined MAC

T1 implements a parameterized signed dot-product engine for INT8 weights and activations:

```text
dot_product = sum(weights[i] * activations[i]) for i = 0 .. N-1
```

## Block Diagram

```mermaid
flowchart TB

    subgraph INPUT["INPUT INTERFACE"]
        W["Weights<br/>W0, W1, W2, W3<br/>4 × signed 8-bit"]
        A["Activations<br/>A0, A1, A2, A3<br/>4 × signed 8-bit"]
        CTRL["Control signals<br/>valid_in · clk · rst_n"]
    end

    subgraph S1["STAGE 1 — MULTIPLICATION"]

        M0["Multiplier 0<br/>W0 × A0<br/>8 × 8 bits"]
        M1["Multiplier 1<br/>W1 × A1<br/>8 × 8 bits"]
        M2["Multiplier 2<br/>W2 × A2<br/>8 × 8 bits"]
        M3["Multiplier 3<br/>W3 × A3<br/>8 × 8 bits"]

        R0[["Register P0<br/>16 bits"]]
        R1[["Register P1<br/>16 bits"]]
        R2[["Register P2<br/>16 bits"]]
        R3[["Register P3<br/>16 bits"]]

        M0 -->|"16 bits"| R0
        M1 -->|"16 bits"| R1
        M2 -->|"16 bits"| R2
        M3 -->|"16 bits"| R3
    end

    subgraph S2["STAGE 2 — PARTIAL SUMS"]

        ADD0["Adder 1<br/>P0 + P1"]
        ADD1["Adder 2<br/>P2 + P3"]

        R4[["Register S0<br/>17 bits"]]
        R5[["Register S1<br/>17 bits"]]

        ADD0 -->|"17 bits"| R4
        ADD1 -->|"17 bits"| R5
    end

    subgraph S3["STAGE 3 — FINAL ACCUMULATION"]

        ADD2["Final adder<br/>S0 + S1"]
        R6[["Output register<br/>18 bits"]]

        ADD2 -->|"18 bits"| R6

        OUT["dot_product<br/>18-bit signed output"]
        VALID["valid_out"]

        R6 -->|"18 bits"| OUT
        R6 --> VALID
    end

    W -->|"8 bits per element"| M0
    W -->|"8 bits per element"| M1
    W -->|"8 bits per element"| M2
    W -->|"8 bits per element"| M3

    A -->|"8 bits per element"| M0
    A -->|"8 bits per element"| M1
    A -->|"8 bits per element"| M2
    A -->|"8 bits per element"| M3

    R0 -->|"16 bits"| ADD0
    R1 -->|"16 bits"| ADD0
    R2 -->|"16 bits"| ADD1
    R3 -->|"16 bits"| ADD1

    R4 -->|"18 bits"| ADD2
    R5 -->|"18 bits"| ADD2

    CTRL -.-> R0
    CTRL -.-> R1
    CTRL -.-> R2
    CTRL -.-> R3
    CTRL -.-> R4
    CTRL -.-> R5
    CTRL -.-> R6

    classDef multiplier fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef adder fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef register fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef output fill:#f3e8ff,stroke:#9333ea,color:#581c87

    class M0,M1,M2,M3 multiplier
    class ADD0,ADD1,ADD2 adder
    class R0,R1,R2,R3,R4,R5,R6 register
    class OUT,VALID output
```

## Datapath summary

| Element | Quantity | Width |
|---|---:|---:|
| Weight inputs | 4 | 8 bits each |
| Activation inputs | 4 | 8 bits each |
| Multipliers | 4 | 8 × 8 bits |
| Product registers | 4 | 16 bits each |
| Partial-sum adders | 2 | 17 bits |
| Partial-sum registers | 2 | 17 bits each |
| Final adder | 1 | 18 bits |
| Output register | 1 | 18 bits |

## Pipeline characteristics

- **Stage 1:** Four parallel multiplications, each followed by an individual 16-bit register.
- **Stage 2:** Two parallel additions, each followed by an individual 18-bit register.
- **Stage 3:** One final addition followed by an 18-bit output register.
- **Latency:** 3 registered stages, with the first output valid two clock periods after the input sampling edge.
- **Throughput:** One dot product per clock cycle after pipeline filling.



## Throughput

Once the pipeline is full, a new input vector can be accepted every clock cycle.

At a 100 MHz clock frequency:

**Throughput = 100 × 10⁶ results/s**

The pipeline can therefore produce **100 million dot products per second**, assuming timing closure at 100 MHz.

## RTL and testbench file locations

| File | Purpose |
|---|---|
| `T1_MAC_unit/T1_MAC_unit.srcs/sources_1/new/mac_unit.sv` | Parameterized RTL implementation |
| `T1_MAC_unit/T1_MAC_unit.srcs/sim_1/new/mac_unit_tb.sv` | Directed self-checking testbench |
| `T1_MAC_unit/T1_MAC_unit.srcs/sim_1/new/mac_unit_tb_maxthroughput.sv` | Maximum-throughput pipeline testbench |

### Inputs and outputs

| Signal | Direction | Description |
|---|---|---|
| `clk` | Input | Rising-edge clock. |
| `rst_n` | Input | Synchronous, active-low reset. |
| `valid_in` | Input | High when the input vectors should be accepted. |
| `weights[N-1:0][7:0]` | Input | Packed vector of signed INT8 weights; `N` defaults to 4. |
| `activations[N-1:0][7:0]` | Input | Packed vector of signed INT8 activations; `N` defaults to 4. |
| `valid_out` | Output | High when `dot_product` contains a valid result. |
| `dot_product[ACC_W-1:0]` | Output | Signed dot product; `ACC_W` defaults to `16 + $clog2(N)`. |





## Verification

The self-checking testbenches compare MAC outputs with independently calculated
expected dot products. The directed tests cover signed values, zeros, and INT8
extremes. The throughput test sends vectors on consecutive clock cycles and
checks the ordered results with a scoreboard.

| Test | Stimulus / behavior | Expected and checked result |
|---|---|---|
| Normal calculation | `[1, 2, 3, 4] · [1, 2, 3, 4]` | `30`. |
| Mixed signs | `[-2, 3, -4, 5] · [3, -2, 2, -1]` | `-25`. |
| Zero inputs | Zero weights with the mixed-sign activations. | `0`. |
| Maximum positive INT8 | All weights and activations are `127`. | `64516`. |
| Minimum negative INT8 | All weights and activations are `-128`. | `65536`. |
| Maximum negative products | Weights are `-128`; activations are `127`. | `-65024`. |
| Maximum throughput | 20 different input vectors, one accepted every clock cycle. | All 20 outputs match the scoreboard; zero errors and one result per cycle. |

The directed testbench logs PASS/FAIL for each result and has a simulation
watchdog. The throughput test reports the transaction and output counts,
errors, clock period, and input interval.

### Run the simulation

1. Open `T1_MAC_unit/T1_MAC_unit.xpr` in Vivado.
2. In Simulation Sources, select `mac_unit_tb` for the directed tests or
   `mac_unit_tb_maxthroughput` for the back-to-back throughput test.
3. Choose **Run Simulation → Run Behavioral Simulation**.
4. Confirm the Tcl console reports all directed tests passing, or for the
   throughput test:

   ```text
   Transactions sent : 20
   Results received  : 20
   Errors            : 0
   SUCCESS: One result per clock cycle!
   ```

### Waveform / chronogram signals

| Signal | What it shows |
|---|---|
| `clk` | 10 ns period (100 MHz). Inputs are sampled on rising edges. |
| `rst_n` | Synchronous active-low reset; low across a rising edge resets the MAC. |
| `valid_in` | Marks an input vector accepted on a rising edge. |
| `weights[N-1:0][7:0]` | Packed signed INT8 weight vector sampled with `valid_in`. |
| `activations[N-1:0][7:0]` | Packed signed INT8 activation vector sampled with `valid_in`. |
| `valid_out` | High when the corresponding dot product is valid. |
| `dot_product[ACC_W-1:0]` | Signed result associated with `valid_out`. |

### Saved simulation results

The testbench console logs and Vivado waveform databases are saved under
`T1/results/`.

| Testbench | Log | Chronogram |
|---|---|---|
| Directed functional tests | [mac_unit_tb.log](./results/mac_unit_tb.log) | [mac_unit_tb.wdb](./results/mac_unit_tb.wdb) |
| Maximum-throughput test | [mac_unit_tb_maxthroughput.log](./results/mac_unit_tb_maxthroughput.log) | [mac_unit_tb_maxthroughput.wdb](./results/mac_unit_tb_maxthroughput.wdb) |

Open a `.wdb` file in Vivado using **File → Open Waveform Database**. The
corresponding `.log` file contains the test output. The throughput run checks
20 transactions, 20 outputs, zero errors, and a 10 ns input interval.

## Synthesize a custom MAC unit

Since the MAC unit is parameterized, you can synthesize a custom configuration using the provided Tcl script. The script accepts two arguments: the number of vector lanes `N` and an optional accumulator width `ACC_W`. If `ACC_W` is not specified, it defaults to `16 + ceil(log2(N))`.



Firstly make sure to set `$env:VIVADO` to the full path of `vivado.bat` before running these commands, for example:

```powershell
$env:VIVADO = "C:\AMDDesignTools\2026.1\Vivado\bin\vivado.bat"
```

From the repository root, run the synthesis-only Tcl script in Vivado GUI mode. For example, to synthesize eight lanes:
```powershell
& $env:VIVADO -mode gui -source T1\python\vivado_synth_custom.tcl -tclargs 8
```

`ACC_W` defaults to `16 + ceil(log2(N))`. To specify a wider accumulator, pass it as the optional second argument:

```powershell
& $env:VIVADO -mode gui -source T1\python\vivado_synth_custom.tcl -tclargs 8 20
```

The script synthesizes the MAC RTL without running a testbench or behavioral simulation. It writes the synthesized Verilog netlist, utilization report, Vivado project, and logs to a timestamped directory under `T1/python/build/`, which is excluded from Git.

For FPGA implementation, use `N=4`; larger vector lengths are not supported. (way too much I/O)


## More Automation

`python/run_mac_flow.py` creates an isolated build, generates seeded vectors, runs synthesis and behavioral simulation, and compares each RTL cycle with the Python model.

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



Generated output is written under `python/build/` and is excluded from Git.
