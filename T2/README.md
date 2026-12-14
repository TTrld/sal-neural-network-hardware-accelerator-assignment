# T2

# System Integration — Block Diagram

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
```mermaid
flowchart TB
    CPU["CPU / Processor<br/>Writes inputs · Starts operation<br/>Reads status and result"]

    BUS["Memory-mapped interface<br/>Address decoder · Register bank · Control FSM"]

    MAC["MAC unit<br/>Four multipliers · Adder tree · Pipeline"]

    CPU <-->|"Address · Write data · Read data · Control"| BUS
    BUS -->|"Weights · Activations · Start"| MAC
    MAC -->|"Status · Result"| BUS
```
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