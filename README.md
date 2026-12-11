# ProblemSet

RTL design projects and problem sets for neural-network hardware accelerators.

## Projects

- `T1/T1_MAC_unit/T1_MAC_unit.xpr` — Vivado project for a SystemVerilog multiply-accumulate unit.
- `T2/` — AXI4-Lite CSR wrapper and simulation for the T1 MAC.

Open a project's `.xpr` file in Vivado. Generated build and simulation files are excluded by `.gitignore`; project sources and constraints remain tracked.

## T1 MAC reference model

`T1/python/mac_unit_reference.py` is a cycle-accurate Python reference for `mac_unit.sv`. It models the signed INT8 multipliers, padded balanced adder tree, configured accumulator-width wrapping, synchronous active-low reset, and `valid_out` pipeline.

Run its unit tests from the model directory:

```powershell
cd T1\python
python -m unittest -v
```

For comparison with a simulation trace, feed one JSON object per rising edge (including reset and invalid cycles) to the reference model. Each input line must contain `weights` and `activations` arrays in lane-index order, plus boolean `valid_in` and `rst_n` fields. It prints one JSON line per non-empty input line with the post-edge `valid_out` and signed `dot_product`. For the default `N=4`, the output-valid signal asserts two rising edges after an input is accepted:

```powershell
Get-Content vectors.jsonl | python mac_unit_reference.py --n 4
```

The model can also be imported as `MacUnitModel` and advanced with `tick(...)` from another test script. Its default parameters match the RTL defaults (`N=4`, `ACC_W=16+ceil(log2(N))`).

### One-command Vivado synthesis and comparison

`T1/python/run_mac_flow.py` generates seeded random vectors and their expected outputs with the Python model, creates an isolated Vivado build, synthesizes the MAC with the selected parameters, then runs the vector-driven RTL testbench to compare every simulated cycle. The original Vivado project is not modified. Generated projects, logs, vectors, and a `result.txt` report are saved under `T1/python/build/test_<date>_<time>/`.

From `T1\python`, run:

```powershell
.\.venv\bin\python.exe .\run_mac_flow.py --n 8 --acc-width 20 --tests 100 --seed 42
```

Vivado must be available as `vivado` on `PATH` or through the `VIVADO` environment variable. Alternatively, pass its batch executable explicitly:

```powershell
.\.venv\bin\python.exe .\run_mac_flow.py --n 8 --acc-width 20 --tests 100 --seed 42 --vivado "C:\AMDDesignTools\2026.1\Vivado\bin\vivado.bat"
```

`--acc-width` defaults to `16 + ceil(log2(N))`; `--seed` makes generated vectors repeatable. The `result.txt` report lists PASS/FAIL, reset and valid inputs, weights and activations, and expected versus actual outputs for every cycle, followed by FPGA utilization counts and percentages for LUTs, registers, block RAM, DSPs, and bonded I/O. A detailed Vivado utilization report is also saved as `utilization.rpt`. A successful run ends with `OVERALL: PASS`. The Tcl flow runs synthesis and behavioral simulation; it does not run implementation or create a bitstream.
