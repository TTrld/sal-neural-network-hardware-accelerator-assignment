import json
import unittest
from io import StringIO

from mac_unit_reference import MacUnitConfig, MacUnitModel, run_jsonl


class MacUnitModelTests(unittest.TestCase):
    def test_pipelined_signed_dot_product(self) -> None:
        model = MacUnitModel()
        self.assertEqual(model.tick([0] * 4, [0] * 4, valid_in=False, rst_n=False), (False, 0))

        weights = [-2, 3, -4, 5]
        activations = [3, -2, 2, -1]
        self.assertEqual(model.tick(weights, activations, valid_in=True), (False, 0))
        self.assertEqual(model.tick([0] * 4, [0] * 4, valid_in=False), (False, 0))
        self.assertEqual(model.tick([0] * 4, [0] * 4, valid_in=False), (True, -25))

    def test_non_power_of_two_lanes_are_zero_padded(self) -> None:
        model = MacUnitModel(MacUnitConfig(n=3))
        model.tick([0] * 3, [0] * 3, valid_in=False, rst_n=False)
        model.tick([2, -3, 4], [5, 6, -7], valid_in=True)
        model.tick([0] * 3, [0] * 3, valid_in=False)
        valid_out, result = model.tick([0] * 3, [0] * 3, valid_in=False)

        self.assertTrue(valid_out)
        self.assertEqual(result, -36)

    def test_single_lane_has_no_adder_pipeline_level(self) -> None:
        model = MacUnitModel(MacUnitConfig(n=1))
        model.tick([0], [0], valid_in=False, rst_n=False)

        self.assertEqual(model.tick([-128], [127], valid_in=True), (True, -16256))

    def test_reset_clears_an_in_flight_valid(self) -> None:
        model = MacUnitModel()
        model.tick([0] * 4, [0] * 4, valid_in=False, rst_n=False)
        model.tick([1] * 4, [1] * 4, valid_in=True)

        self.assertEqual(model.tick([0] * 4, [0] * 4, valid_in=False, rst_n=False), (False, 0))
        self.assertEqual(model.tick([0] * 4, [0] * 4, valid_in=False), (False, 0))

    def test_accumulator_result_wraps_to_configured_width(self) -> None:
        model = MacUnitModel(MacUnitConfig(n=4, acc_width=16))
        model.tick([0] * 4, [0] * 4, valid_in=False, rst_n=False)
        model.tick([128 - 1] * 4, [128 - 1] * 4, valid_in=True)
        model.tick([0] * 4, [0] * 4, valid_in=False)
        valid_out, result = model.tick([0] * 4, [0] * 4, valid_in=False)

        self.assertTrue(valid_out)
        self.assertEqual(result, -1020)

    def test_rejects_values_outside_int8(self) -> None:
        model = MacUnitModel()
        with self.assertRaisesRegex(ValueError, "signed INT8"):
            model.tick([128, 0, 0, 0], [0] * 4, valid_in=False)

    def test_jsonl_runner_reports_post_edge_outputs(self) -> None:
        reset = {
            "weights": [0] * 4,
            "activations": [0] * 4,
            "valid_in": False,
            "rst_n": False,
        }
        inputs = [
            reset,
            {
                "weights": [2, -3, 4, 5],
                "activations": [5, 6, -7, 0],
                "valid_in": True,
                "rst_n": True,
            },
            {**reset, "rst_n": True},
            {**reset, "rst_n": True},
        ]
        source = StringIO("".join(json.dumps(cycle) + "\n" for cycle in inputs))
        destination = StringIO()

        run_jsonl(source, destination, MacUnitConfig())

        outputs = [json.loads(line) for line in destination.getvalue().splitlines()]
        self.assertEqual(
            outputs,
            [
                {"cycle": 1, "valid_out": False, "dot_product": 0},
                {"cycle": 2, "valid_out": False, "dot_product": 0},
                {"cycle": 3, "valid_out": False, "dot_product": 0},
                {"cycle": 4, "valid_out": True, "dot_product": -36},
            ],
        )


if __name__ == "__main__":
    unittest.main()
