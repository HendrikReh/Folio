import json
import unittest

from interaction_report import summarize, TARGETS


def log(rating=50):
    lines = ["interaction Release M4 Pro macOS 27.3 imported=64...256"]
    for name, limit in TARGETS.items():
        p95 = rating if name == "window.rating" else limit or 500
        values = [9000, p95] + [1] * 18
        lines.append(f"interaction {name} ms first=9000 p95={p95} repeated={json.dumps(values)}")
    return "\n".join(lines + ["Suite InteractionTests passed after 2 seconds."])


class ReportTests(unittest.TestCase):
    def test_limit_is_inclusive_and_controls_are_unbounded(self):
        self.assertFalse(summarize([log(), log()])[1])
        table, over = summarize([log(), log(50.01)])
        self.assertTrue(over)
        self.assertIn("1 / 2  OVER", table)
        self.assertEqual(table.count("OVER"), 1)
        self.assertIn("50.01", table)

    def test_incomplete_or_incomparable_runs_fail(self):
        for other in [log().replace("passed", "failed"), log().replace("M4", "M3"),
                      log().replace("window.rating", "other"), log() + "\n" + log(),
                      log().replace("p95=50 ", "p95=51 "), log().replace("9000,", "NaN,")]:
            with self.assertRaises(ValueError):
                summarize([log(), other])
        with self.assertRaises(ValueError):
            summarize([log()])


if __name__ == "__main__":
    unittest.main()
