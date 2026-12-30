import json
import unittest

from interaction_report import summarize, STAGES, TARGETS


def log(rating=50):
    lines = ["interaction Release M4 Pro macOS 27.3 imported=64...256"]
    for name, limit in TARGETS.items():
        p95 = rating if name == "window.rating" else limit or 500
        values = [9000, p95] + [1] * 18
        lines.append(f"interaction {name} ms first=9000 p95={p95} repeated={json.dumps(values)}")
    return "\n".join(lines + ["Suite InteractionTests passed after 2 seconds."])


def traced():
    lines = [log()]
    for name, limit in TARGETS.items():
        lines.append(f"load {name} cores=14 before=10 during=80")
        if name not in STAGES:
            continue
        for i, elapsed in enumerate([9000, 9000, limit or 500] + [1] * 18):
            # The slowest trial waits for display. The p95 trial waits earlier.
            keys = STAGES[name].split()
            longest = keys[0] if i == 2 else "visible"
            fields = " ".join(f"{key}={elapsed if key == longest else 0}" for key in keys)
            lines.append(f"trace {name} {i} ms {fields}")
    return "\n".join(lines)


class ReportTests(unittest.TestCase):
    def test_intervals_belong_to_the_actual_p95_trial(self):
        table, over = summarize([traced(), traced()], stages=True)
        self.assertFalse(over)
        self.assertIn("CPU 10.0% -> 80.0%  p95 trial 2 = 50.00 ms\n  early badges: 0 / 20 repeats\n  longest: enqueued", table)

    def test_existing_observer_can_display_the_rating_before_writer_return(self):
        full = traced()
        early = "\n".join(
            "trace window.rating 2 ms enqueued=0 dequeued=0 writing=10 changed=1 observed=39"
            if row.startswith("trace window.rating 2 ") else row for row in full.splitlines()
        )
        table, _ = summarize([full, early], stages=True)
        self.assertIn("early badges: 1 / 20 repeats\n  longest: observed", table)
        with self.assertRaises(ValueError):
            summarize([full, early.replace("observed=39", "observed=38")], stages=True)

    def test_stage_validation_requires_complete_matching_samples_and_load(self):
        valid = traced()
        for other in [log(), valid.replace("before=10 ", "before=110 "),
                      valid.replace("enqueued=50 ", "enqueued=49 "),
                      valid.replace("visible=9000", "visible=nan"),
                      valid.replace("rating 2 ms", "rating 1 ms"),
                      valid.replace("trace window.filter 0 ", "ignored "),
                      valid.replace("fetched=", "missing=")]:
            with self.assertRaises(ValueError):
                summarize([valid, other], stages=True)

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
