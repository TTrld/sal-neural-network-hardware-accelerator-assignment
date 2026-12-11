"""Generate reference vectors, then synthesize and simulate mac_unit in Vivado."""

from __future__ import annotations

import argparse
import os
import random
import shutil
import subprocess
from datetime import datetime
from pathlib import Path

from mac_unit_reference import MacUnitConfig, MacUnitModel


def write_vectors(
    output_path: Path,
    config: MacUnitConfig,
    test_count: int,
    seed: int,
) -> int:
    """Write inputs and Python-model outputs in the vector testbench format."""
    rng = random.Random(seed)
    model = MacUnitModel(config)
    cycle_count = 0

    with output_path.open("w", encoding="ascii", newline="\n") as vectors:
        def write_cycle(
            rst_n: bool,
            valid_in: bool,
            weights: list[int],
            activations: list[int],
        ) -> None:
            nonlocal cycle_count
            valid_out, dot_product = model.tick(
                weights,
                activations,
                valid_in=valid_in,
                rst_n=rst_n,
            )
            fields = [int(rst_n), int(valid_in)]
            for weight, activation in zip(weights, activations):
                fields.extend((weight, activation))
            fields.extend((int(valid_out), dot_product))
            vectors.write(" ".join(map(str, fields)) + "\n")
            cycle_count += 1

        zeros = [0] * config.n
        write_cycle(False, False, zeros, zeros)
        for _ in range(test_count):
            weights = [rng.randint(-128, 127) for _ in range(config.n)]
            activations = [rng.randint(-128, 127) for _ in range(config.n)]
            write_cycle(True, rng.random() < 0.75, weights, activations)

        for _ in range(config.levels + 1):
            write_cycle(True, False, zeros, zeros)

    return cycle_count


def find_vivado(requested: str | None) -> str:
    candidate = requested or os.environ.get("VIVADO") or "vivado"
    resolved = shutil.which(candidate)
    if resolved:
        return resolved
    if Path(candidate).is_file():
        return str(Path(candidate).resolve())
    raise FileNotFoundError(
        "Vivado was not found. Add vivado to PATH or pass --vivado "
        "with the path to vivado.bat."
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--n", type=int, default=4, help="number of INT8 lanes (default: 4)")
    parser.add_argument(
        "--acc-width",
        type=int,
        default=None,
        help="accumulator width (default: 16 + ceil(log2(n)))",
    )
    parser.add_argument(
        "--tests",
        type=int,
        default=100,
        help="number of random input cycles (default: 100)",
    )
    parser.add_argument("--seed", type=int, default=1, help="random seed (default: 1)")
    parser.add_argument(
        "--vivado",
        default=None,
        help="Vivado executable or vivado.bat path (or set VIVADO)",
    )
    args = parser.parse_args()

    try:
        if args.tests < 1:
            raise ValueError("--tests must be at least 1")
        config = MacUnitConfig(n=args.n, acc_width=args.acc_width)
        vivado = find_vivado(args.vivado)
    except (TypeError, ValueError, FileNotFoundError) as error:
        parser.error(str(error))

    script_dir = Path(__file__).resolve().parent
    build_root = script_dir / "build"
    build_root.mkdir(parents=True, exist_ok=True)
    run_name = datetime.now().astimezone().strftime("test_%Y-%m-%d_%H-%M-%S_%f")
    build_dir = build_root / run_name
    build_dir.mkdir()
    vectors_path = build_dir / "mac_vectors.txt"
    cycle_count = write_vectors(vectors_path, config, args.tests, args.seed)
    tcl_script = script_dir / "vivado_mac_flow.tcl"

    vivado_args = [
        vivado,
        "-mode",
        "batch",
        "-source",
        str(tcl_script),
        "-tclargs",
        str(build_dir),
        str(vectors_path),
        str(config.n),
        str(config.resolved_acc_width),
    ]
    if Path(vivado).suffix.lower() in {".bat", ".cmd"}:
        command = [
            os.environ.get("COMSPEC", "cmd.exe"),
            "/d",
            "/c",
            subprocess.list2cmdline(vivado_args),
        ]
    else:
        command = vivado_args

    print(
        f"Running Vivado with N={config.n}, ACC_W={config.resolved_acc_width}, "
        f"seed={args.seed}; generated {cycle_count} cycles."
    )
    print(f"Build and vector files: {build_dir}")
    print(f"Simulation report: {build_dir / 'result.txt'}")
    return subprocess.run(command, check=False).returncode


if __name__ == "__main__":
    raise SystemExit(main())
