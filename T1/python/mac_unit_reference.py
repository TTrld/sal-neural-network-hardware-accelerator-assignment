"""Cycle-accurate reference model and JSONL runner for mac_unit.sv."""

from __future__ import annotations

import argparse
import json
import sys
from dataclasses import dataclass
from typing import TextIO


@dataclass(frozen=True)
class MacUnitConfig:
    """Configuration matching the mac_unit SystemVerilog parameters."""

    n: int = 4
    acc_width: int | None = None

    def __post_init__(self) -> None:
        if type(self.n) is not int:
            raise TypeError("n must be an integer")
        if self.n < 1:
            raise ValueError("n must be at least 1")
        if self.acc_width is not None and type(self.acc_width) is not int:
            raise TypeError("acc_width must be an integer")
        if self.acc_width is not None and self.acc_width < 16:
            raise ValueError("acc_width must be at least 16")

    @property
    def resolved_acc_width(self) -> int:
        if self.acc_width is not None:
            return self.acc_width
        return 16 + (self.n - 1).bit_length()

    @property
    def levels(self) -> int:
        return (self.n - 1).bit_length()

    @property
    def padded_n(self) -> int:
        return 1 << self.levels


def _signed(value: int, width: int) -> int:
    """Interpret the low ``width`` bits of value as a signed integer."""
    value &= (1 << width) - 1
    sign_bit = 1 << (width - 1)
    return value - (1 << width) if value & sign_bit else value


class MacUnitModel:
    """Stateful, cycle-by-cycle model of the RTL MAC pipeline.

    Call :meth:`tick` once per rising clock edge. The returned values are the
    outputs immediately after that edge's synchronous register updates.
    """

    def __init__(self, config: MacUnitConfig = MacUnitConfig()) -> None:
        self.config = config
        self._products = [0] * config.padded_n
        self._tree_registers = [
            [0] * (config.padded_n >> level)
            for level in range(1, config.levels + 1)
        ]
        self._valid_pipeline = [False] * (config.levels + 1)

    def tick(
        self,
        weights: list[int] | tuple[int, ...],
        activations: list[int] | tuple[int, ...],
        *,
        valid_in: bool,
        rst_n: bool = True,
    ) -> tuple[bool, int]:
        """Advance one rising edge and return ``(valid_out, dot_product)``."""
        self._validate_inputs(weights, activations, valid_in, rst_n)

        if not rst_n:
            self._products = [0] * self.config.padded_n
            self._tree_registers = [
                [0] * (self.config.padded_n >> level)
                for level in range(1, self.config.levels + 1)
            ]
            self._valid_pipeline = [False] * (self.config.levels + 1)
            return False, 0

        old_products = self._products
        old_tree_registers = self._tree_registers

        next_products = [0] * self.config.padded_n
        for index, (weight, activation) in enumerate(zip(weights, activations)):
            next_products[index] = _signed(weight * activation, 16)

        next_tree_registers: list[list[int]] = []
        width = self.config.resolved_acc_width
        for level in range(1, self.config.levels + 1):
            previous_level = (
                old_products if level == 1 else old_tree_registers[level - 2]
            )
            next_tree_registers.append(
                [
                    _signed(previous_level[2 * index] + previous_level[2 * index + 1], width)
                    for index in range(len(previous_level) // 2)
                ]
            )

        old_valid_pipeline = self._valid_pipeline
        self._products = next_products
        self._tree_registers = next_tree_registers
        self._valid_pipeline = [valid_in, *old_valid_pipeline[:-1]]

        if self.config.levels == 0:
            dot_product = _signed(self._products[0], width)
        else:
            dot_product = self._tree_registers[-1][0]
        return self._valid_pipeline[-1], dot_product

    def _validate_inputs(
        self,
        weights: list[int] | tuple[int, ...],
        activations: list[int] | tuple[int, ...],
        valid_in: bool,
        rst_n: bool,
    ) -> None:
        if len(weights) != self.config.n or len(activations) != self.config.n:
            raise ValueError(f"weights and activations must each contain {self.config.n} values")
        if type(valid_in) is not bool or type(rst_n) is not bool:
            raise TypeError("valid_in and rst_n must be booleans")
        for name, values in (("weights", weights), ("activations", activations)):
            for index, value in enumerate(values):
                if type(value) is not int:
                    raise TypeError(f"{name}[{index}] must be an integer")
                if not -128 <= value <= 127:
                    raise ValueError(f"{name}[{index}] must fit in signed INT8")


def _read_cycle(line: str) -> tuple[list[int], list[int], bool, bool]:
    try:
        cycle = json.loads(line)
    except json.JSONDecodeError as error:
        raise ValueError(f"invalid JSON: {error.msg}") from error
    if not isinstance(cycle, dict):
        raise ValueError("each JSON value must be an object")

    required = {"weights", "activations", "valid_in", "rst_n"}
    if set(cycle) != required:
        raise ValueError(
            "expected exactly these keys: " + ", ".join(sorted(required))
        )
    for key in ("weights", "activations"):
        if not isinstance(cycle[key], list):
            raise ValueError(f"{key} must be a JSON array")
        if any(type(value) is not int for value in cycle[key]):
            raise ValueError(f"every {key} value must be an integer")
    for key in ("valid_in", "rst_n"):
        if type(cycle[key]) is not bool:
            raise ValueError(f"{key} must be a boolean")
    return cycle["weights"], cycle["activations"], cycle["valid_in"], cycle["rst_n"]


def run_jsonl(
    source: TextIO,
    destination: TextIO,
    config: MacUnitConfig,
) -> None:
    """Read one input cycle per JSONL line and write its post-edge outputs."""
    model = MacUnitModel(config)
    cycle_number = 0
    for line_number, line in enumerate(source, start=1):
        if not line.strip():
            continue
        try:
            weights, activations, valid_in, rst_n = _read_cycle(line)
            valid_out, dot_product = model.tick(
                weights,
                activations,
                valid_in=valid_in,
                rst_n=rst_n,
            )
        except (TypeError, ValueError) as error:
            raise ValueError(f"line {line_number}: {error}") from error

        cycle_number += 1
        destination.write(
            json.dumps(
                {
                    "cycle": cycle_number,
                    "valid_out": valid_out,
                    "dot_product": dot_product,
                }
            )
            + "\n"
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
    args = parser.parse_args()

    try:
        config = MacUnitConfig(n=args.n, acc_width=args.acc_width)
        run_jsonl(sys.stdin, sys.stdout, config)
    except ValueError as error:
        parser.error(str(error))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
