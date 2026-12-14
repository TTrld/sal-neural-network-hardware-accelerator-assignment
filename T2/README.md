# T2: System Integration

## Register Map

The peripheral uses a 32-bit data bus and byte-addressed offsets. All registers
are 32 bits wide on the bus; the MAC input registers store signed INT8 values.
Writes are sampled on the rising clock edge. Reads are combinational, and
`bus_ready` is always high, so accesses complete without wait states.

| Offset | Register | Access / reset | Fields and behavior |
|---|---|---|---|
| `0x00` | Weight 0 (`W0`) | Read/write; `0x00000000` | Write bits `[7:0]` as signed INT8; bits `[31:8]` are ignored. Reads sign-extend the stored value to 32 bits. |
| `0x04` | Weight 1 (`W1`) | Read/write; `0x00000000` | Same format as `W0`. |
| `0x08` | Weight 2 (`W2`) | Read/write; `0x00000000` | Same format as `W0`. |
| `0x0C` | Weight 3 (`W3`) | Read/write; `0x00000000` | Same format as `W0`. |
| `0x10` | Activation 0 (`A0`) | Read/write; `0x00000000` | Write bits `[7:0]` as signed INT8; bits `[31:8]` are ignored. Reads sign-extend the stored value to 32 bits. |
| `0x14` | Activation 1 (`A1`) | Read/write; `0x00000000` | Same format as `A0`. |
| `0x18` | Activation 2 (`A2`) | Read/write; `0x00000000` | Same format as `A0`. |
| `0x1C` | Activation 3 (`A3`) | Read/write; `0x00000000` | Same format as `A0`. |
| `0x20` | Control (`CONTROL`) | Write-only; no stored value (reads return `0`) | Write bit 0 as `1` to request START; bits `[31:1]` are ignored. A request is accepted while idle or done and ignored while busy. |
| `0x24` | Status (`STATUS`) | Read-only; `0x00000000` | Bit 0: `BUSY`; bit 1: `DONE`; bits `[31:2]` read as zero. |
| `0x28` | Result (`RESULT`) | Read-only; `0x00000000` | Signed 18-bit result in bits `[17:0]`; bits `[31:18]` are sign extension. The result is available when `DONE` is set. |

### Operating sequence

1. Write `W0`–`W3` and `A0`–`A3`.
2. Write `1` to `CONTROL` to start the dot product.
3. Poll `STATUS` until `DONE` (bit 1) is set. `BUSY` (bit 0) is high during computation.
4. Read the signed result from `RESULT`.

Reset clears the input registers, status, and result. While `BUSY` is high,
input writes and new START requests are ignored. Unmapped reads return zero and
unmapped writes have no effect.

## Simulation Chronogram Guide

The waveform contains both DUT bus signals and testbench bookkeeping signals.
The table below explains the signals and how to interpret them during a run.

| Signal | Role | How to read it in the waveform |
|---|---|---|
| `clk` | Testbench clock | Toggles every 5 ns (10 ns period). Writes are accepted on rising edges. |
| `rst_n` | Active-low reset | Low resets the peripheral; high allows normal operation. |
| `bus_cs` | Bus chip select | High marks an active bus access. |
| `bus_we` | Bus direction | High means write; low means read, when `bus_cs` is high. |
| `bus_addr[7:0]` | Register byte offset | Identifies the selected register, e.g. `0x20` for CONTROL or `0x24` for STATUS. |
| `bus_wdata[31:0]` | Write data | Carries the value being written. Input registers use the low 8 bits; START uses bit 0 at `0x20`. |
| `bus_rdata[31:0]` | Read data | Combinational response for a selected read. STATUS bit 0 is BUSY and bit 1 is DONE. |
| `bus_ready` | Bus handshake | Constant high, so no wait state is inserted. |
| `read_value[31:0]` | Testbench sample | Captures `bus_rdata` during a read; the testbench checks status and result values from it. |
| `timeout_count` | Testbench poll counter | Cleared at the start of each `wait_done` call and incremented for each STATUS read. It must stay below 20. |

### Typical transaction sequence

| Phase | Bus activity | Expected observation |
|---|---|---|
| Reset | `rst_n = 0`, then set it to `1` | STATUS and RESULT read as zero. |
| Load inputs | `bus_cs = 1`, `bus_we = 1`; addresses `0x00`–`0x1C` | Each write is accepted on a rising edge while idle. |
| Start | Write `1` to `0x20` | START is issued; STATUS reports BUSY = 1 and DONE = 0. |
| Busy checks | Attempt to write `99` to `W0` and issue another START | Both requests are ignored; `W0` remains unchanged. |
| Wait for completion | Read `0x24` with `bus_we = 0` | STATUS changes from `0x00000001` (BUSY) to `0x00000002` (DONE). |
| Read result | Read `0x28` with `bus_we = 0` | The first test returns `0x0000001E` (30); the testbench compares it with the expected result. |

### Reset during an active calculation

This aborts the in-flight calculation and clears the input registers,
BUSY, DONE, and RESULT. After reset is released, the testbench verifies those
values are zero, reloads the vectors, and successfully starts the next
calculation.

| Phase | Bus / reset activity | Expected observation |
|---|---|---|
| Start operation | Write `1` to `CONTROL`, then read `STATUS` | BUSY is `1`; the MAC is processing the previously loaded vectors. |
| Assert reset | Set `rst_n = 0` across two rising edges | The operation is cancelled; the MAC pipeline and peripheral registers reset. |
| Release reset | Set `rst_n = 1`, then read STATUS, RESULT, and all input registers | STATUS, RESULT, and all eight inputs read as zero; DONE is not asserted. |
| Restart | Write new input vectors and START | The peripheral operates normally and produces the new result. |

## System Block Diagram

```mermaid
flowchart TB

    CPU["CPU / Processor<br/>Memory-mapped accesses"]

    subgraph PERIPHERAL["DOT PRODUCT PERIPHERAL"]
        direction TB

        subgraph BUS["Memory-mapped interface"]
            DEC["Address decoder<br/>Read / Write control"]
            REG["Input register bank<br/>W0–W3, A0–A3<br/>8 × 32-bit registers"]
            STATUS["Control / Status registers<br/>START · BUSY · DONE"]
            RESULT["Result register<br/>18-bit signed"]
        end

        FSM["Controller FSM<br/>IDLE · COMPUTE · DONE"]

        MAC["T1 — MAC Unit<br/>4 parallel multipliers<br/>Pipelined adder tree<br/>N = 4"]
    end

    CPU -->|"Address, Write data,<br/>Read/Write control"| DEC
    DEC -->|"Write enable / address"| REG
    DEC -->|"Control access"| STATUS
    DEC -->|"Read selection"| RESULT

    REG -->|"Weights and activations<br/>4 × signed INT8"| MAC
    STATUS -->|"START request"| FSM
    FSM -->|"valid_in"| MAC
    MAC -->|"valid_out"| FSM
    MAC -->|"18-bit dot_product"| RESULT
    FSM -->|"BUSY / DONE updates"| STATUS

    RESULT -->|"Read data"| CPU
    STATUS -->|"Read data"| CPU

    classDef cpu fill:#dbeafe,stroke:#2563eb,color:#1e3a8a
    classDef interface fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef control fill:#f3e8ff,stroke:#9333ea,color:#581c87
    classDef mac fill:#dcfce7,stroke:#16a34a,color:#14532d

    class CPU cpu
    class DEC,REG,STATUS,RESULT interface
    class FSM control
    class MAC mac
```

## Simplified Data Flow

```mermaid
flowchart TB
    CPU["CPU / Processor<br/>"]

    BUS["Memory-mapped interface<br/>"]

    MAC["MAC unit<br/>"]

    CPU <-->|"Address · Write data · Read data · Control"| BUS
    BUS -->|"Weights · Activations · Start"| MAC
    MAC -->|"Status · Result"| BUS
```

## Controller FSM

```mermaid
stateDiagram-v2
    [*] --> IDLE

    IDLE --> COMPUTE: START accepted
    COMPUTE --> DONE: mac_valid_out = 1
    DONE --> COMPUTE: START accepted

    note right of IDLE
        BUSY = 0
        DONE = 0
        Waiting for START
    end note

    note right of COMPUTE
        BUSY = 1
        DONE = 0
        MAC is processing
        Ignore writes and START
    end note

    note right of DONE
        BUSY = 0
        DONE = 1
        Result available
        Waiting for next START
    end note
```