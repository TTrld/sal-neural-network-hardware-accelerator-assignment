# T2 — CSR MAC Peripheral

## Assignment description

Integrate the T1 dot-product engine (`N = 4`) with a memory-mapped
Control/Status Register (CSR) interface. The CPU-facing interface must load
four signed INT8 weights and four signed INT8 activations, request a
calculation, poll its status, and read the signed result. The design must
document its register map, bus timing, controller behavior, reset behavior,
and behavior when writes or START requests arrive while busy.

## Overview

T2 wraps the existing T1 MAC unit with an input register bank, address decoder,
and controller FSM. The MAC result is 18-bit signed for four INT8 products and
is sign-extended when read over the 32-bit bus. The T1 `mac_unit.sv` is reused;
it is not modified for this integration.


## System block diagram

```mermaid
flowchart TB
    CPU["CPU / Processor<br/>Memory-mapped accesses"]

    subgraph PERIPHERAL["DOT PRODUCT PERIPHERAL"]
        direction TB
        DEC["Address decoder<br/>Read / Write control"]
        REG["Input register bank<br/>W0–W3, A0–A3<br/>8 × signed INT8"]
        FSM["Controller FSM<br/>IDLE · COMPUTE · DONE"]
        MAC["T1 MAC Unit<br/>N = 4<br/>Pipelined dot product"]
        STATUS["STATUS<br/>BUSY · DONE"]
        RESULT["RESULT<br/>18-bit signed"]

        DEC --> REG
        DEC --> FSM
        REG -->|"Weights and activations"| MAC
        FSM -->|"valid_in"| MAC
        MAC -->|"valid_out"| FSM
        MAC -->|"dot_product"| RESULT
        FSM --> STATUS
    end

    CPU -->|"Address, write data,<br/>chip select, direction"| DEC
    DEC -->|"Read data"| CPU
    STATUS -->|"Read data"| CPU
    RESULT -->|"Read data"| CPU

    classDef cpu fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef interface fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef compute fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef control fill:#f3e8ff,stroke:#9333ea,color:#581c87
    classDef output fill:#f3e8ff,stroke:#9333ea,color:#581c87

    class CPU cpu
    class DEC,REG,RESULT interface
    class MAC compute
    class FSM control
    class STATUS output
```

## Interface and timing

| Signal | Direction | Description |
|---|---|---|
| `clk` | Input | Rising-edge clock. |
| `rst_n` | Input | Synchronous, active-low reset. |
| `bus_cs` | Input | Selects an active bus access. |
| `bus_we` | Input | High for write; low for read when `bus_cs` is high. |
| `bus_addr[7:0]` | Input | Byte offset of the selected register. |
| `bus_wdata[31:0]` | Input | Write data. The INT8 inputs use bits `[7:0]`. |
| `bus_rdata[31:0]` | Output | Combinational read data for a selected read. |
| `bus_ready` | Output | Tied high; accesses have no wait states. |

Writes are accepted on a rising edge when `bus_cs && bus_we` is true and the
peripheral is not busy. Reads are combinational while `bus_cs` is high and
`bus_we` is low.

## Register map

All registers are 32-bit bus locations. Weight and activation registers store
only the low signed INT8 byte; reads sign-extend that byte to 32 bits.

| Offset | Register | Access / reset | Fields and behavior |
|---|---|---|---|
| `0x00` | Weight 0 (`W0`) | Read/write; `0x00000000` | Write bits `[7:0]` as signed INT8; bits `[31:8]` are ignored. Read is sign-extended. |
| `0x04` | Weight 1 (`W1`) | Read/write; `0x00000000` | Same format as `W0`. |
| `0x08` | Weight 2 (`W2`) | Read/write; `0x00000000` | Same format as `W0`. |
| `0x0C` | Weight 3 (`W3`) | Read/write; `0x00000000` | Same format as `W0`. |
| `0x10` | Activation 0 (`A0`) | Read/write; `0x00000000` | Write bits `[7:0]` as signed INT8; bits `[31:8]` are ignored. Read is sign-extended. |
| `0x14` | Activation 1 (`A1`) | Read/write; `0x00000000` | Same format as `A0`. |
| `0x18` | Activation 2 (`A2`) | Read/write; `0x00000000` | Same format as `A0`. |
| `0x1C` | Activation 3 (`A3`) | Read/write; `0x00000000` | Same format as `A0`. |
| `0x20` | Control (`CONTROL`) | Write-only; reads return `0` | Write bit 0 as `1` to request START; bits `[31:1]` are ignored. Accepted in IDLE or DONE; ignored while BUSY. |
| `0x24` | Status (`STATUS`) | Read-only; `0x00000000` | Bit 0: `BUSY`; bit 1: `DONE`; bits `[31:2]` read as zero. |
| `0x28` | Result (`RESULT`) | Read-only; `0x00000000` | Signed result in bits `[17:0]`; bits `[31:18]` are sign extension. Valid when `DONE` is set. |

Unmapped reads return zero and unmapped writes have no effect. Input register
writes are ignored while BUSY is high.

## Controller FSM

| State | `BUSY` | `DONE` | Behavior |
|---|---:|---:|---|
| IDLE | 0 | 0 | Waits for START; accepts the request and launches the MAC. |
| COMPUTE | 1 | 0 | Waits for MAC completion; input writes and new START requests are ignored. |
| DONE | 0 | 1 | Result is available; accepts a new START and clears DONE. |

Reset in any state returns the controller to IDLE and clears status and result.
Reset also clears the input registers and MAC pipeline, cancelling any
in-progress calculation.

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> COMPUTE: START accepted
    COMPUTE --> DONE: mac_valid_out
    DONE --> COMPUTE: START accepted

    note right of IDLE
        BUSY = 0
        DONE = 0
    end note

    note right of COMPUTE
        BUSY = 1
        DONE = 0
        Ignore input writes and START
    end note

    note right of DONE
        BUSY = 0
        DONE = 1
        Result available
    end note
```

## Verification

The self-checking peripheral testbench writes and reads the memory-mapped
registers and checks status and result values against expected results. Here is a summary of the test phases and expected results:

| Test | Stimulus / behavior | Expected and checked result |
|---|---|---|
| Reset at startup | Reset, then read STATUS and RESULT. | Both read as zero. |
| Basic dot product | `[1, 2, 3, 4] · [1, 2, 3, 4]` | `30` (`0x0000001E`). |
| Busy protection | While busy, write `99` to `W0` and issue another START. | Both are ignored; `W0` remains `1` and the result remains `30`. |
| Reset during calculation | Start a new operation, assert reset while BUSY, then read back the registers. | Operation is aborted; STATUS, RESULT, and all eight inputs read as zero. |
| Restart after reset | Load new inputs: `[2, 0, -1, 3] · [4, 7, 5, 2]`. | `9` (`0x00000009`). |
| INT8 minimum values | All weights and activations are `-128`. | `65536` (`0x00010000`). |
| Reset while idle | Assert reset after the final operation. | STATUS and RESULT read as zero. |

The testbench polls STATUS for up to 20 reads while waiting for DONE and fails
with `$fatal` on a timeout or mismatch. It also logs bus transactions, test
phases, and checked results to the simulator console.

### Waveform / chronogram signals

| Signal | What it shows |
|---|---|
| `clk` | 10 ns period; writes are sampled on rising edges. |
| `rst_n` | Low across a rising edge resets the peripheral and cancels an active operation. |
| `bus_cs` | High during a bus access. |
| `bus_we` | High for writes; low for reads. |
| `bus_addr[7:0]` | Selected register byte offset. |
| `bus_wdata[31:0]` | Write payload; START is bit 0 at offset `0x20`. |
| `bus_rdata[31:0]` | Read response; STATUS transitions from `0x1` (BUSY) to `0x2` (DONE). |
| `bus_ready` | Always high; no wait cycles. |
| `read_value[31:0]` | Testbench copy of the most recently read bus value. |
| `timeout_count` | Number of STATUS reads in the current `wait_done` call; must remain below 20. |

### Run the simulation

1. Open `T2_CSR_MAC_unit/T2_CSR_MAC_unit.xpr` in Vivado.
2. In Simulation Sources, select `mac_peripheral_tb` as the simulation top if
   it is not already selected.
3. Choose **Run Simulation → Run Behavioral Simulation**.
4. The Tcl console should end with:

   ```text
   PASS: all peripheral tests completed successfully
   ```

The testbench source is
`T2_CSR_MAC_unit/T2_CSR_MAC_unit.srcs/sim_1/imports/sim_1/mac_peripheral_tb.sv`.
The integrated project was verified with Vivado XSim 2026.1.

### Saved simulation results

The integrated testbench log and Vivado waveform database are saved under
`T2/results/`.

| Testbench | Log | Chronogram |
|---|---|---|
| CSR peripheral integration | [mac_peripheral_tb.log](./results/mac_peripheral_tb.log) | [mac_peripheral_tb.wdb](./results/mac_peripheral_tb.wdb) |

Open the `.wdb` file in Vivado using **File → Open Waveform Database**. The
`.log` file shows the bus transactions, reset-abort check, expected results,
and final PASS message.

## RTL and testbench file locations

| File | Purpose |
|---|---|
| `T2_CSR_MAC_unit/T2_CSR_MAC_unit.srcs/sources_1/mac_peripheral.sv` | CSR peripheral, address decoder, input registers, and MAC integration. |
| `T2_CSR_MAC_unit/T2_CSR_MAC_unit.srcs/sources_1/mac_controller.sv` | IDLE / COMPUTE / DONE controller FSM. |
| `T2_CSR_MAC_unit/T2_CSR_MAC_unit.srcs/sources_1/mac_unit.sv` | MAC unit used by the T2 project. |
| `T2_CSR_MAC_unit/T2_CSR_MAC_unit.srcs/sim_1/imports/sim_1/mac_peripheral_tb.sv` | Integrated peripheral self-checking testbench and current simulation top. |
| `T2_CSR_MAC_unit/T2_CSR_MAC_unit.srcs/sim_1/imports/sim_1/mac_unit_tb.sv` | MAC unit testbench; disabled in the T2 project simulation set. |
