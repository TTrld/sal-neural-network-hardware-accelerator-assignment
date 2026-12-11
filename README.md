# ProblemSet

RTL design projects and problem sets for neural-network hardware accelerators.

## Projects

- `T1/T1_MAC_unit/T1_MAC_unit.xpr` — Vivado project for a SystemVerilog multiply-accumulate unit.
- `T2/` — reserved for the next project.

Open a project's `.xpr` file in Vivado. Generated build and simulation files are excluded by `.gitignore`; project sources and constraints remain tracked.

## T1 MAC reference model

`T1/T1_MAC_unit/python/mac_unit_reference.py` is a cycle-accurate Python reference for `mac_unit.sv`. It models the signed INT8 multipliers, padded balanced adder tree, configured accumulator-width wrapping, synchronous active-low reset, and `valid_out` pipeline.

Run its unit tests from the model directory:

```powershell
cd T1\T1_MAC_unit\python
python -m unittest -v
```

For comparison with a simulation trace, feed one JSON object per rising edge (including reset and invalid cycles) to the reference model. Each input line must contain `weights` and `activations` arrays in lane-index order, plus boolean `valid_in` and `rst_n` fields. It prints one JSON line per non-empty input line with the post-edge `valid_out` and signed `dot_product`. For the default `N=4`, the output-valid signal asserts two rising edges after an input is accepted:

```powershell
Get-Content vectors.jsonl | python mac_unit_reference.py --n 4
```

The model can also be imported as `MacUnitModel` and advanced with `tick(...)` from another test script. Its default parameters match the RTL defaults (`N=4`, `ACC_W=16+ceil(log2(N))`).
