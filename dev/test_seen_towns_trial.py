"""tools/seen_towns_trial.py: the days of undated lines, the measure and the verdict. The numbers are made for the test."""
import datetime as dt, os, sys, unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
import seen_towns_trial as T


def stat(clock, name, xp, deaths, ticks):
    return f"{clock}.000 INF {name}: lua: stat level=30 xp={xp} quests=0 deaths={deaths} money=1 ticks={ticks} idle=0"


class Trial(unittest.TestCase):
    def test_halves(self):
        self.assertEqual([T.half(g) for g in ("born3a", "born4h", "born17h", "born4a-manbel", "aw")], ["on", "off", "on", None, None])

        self.assertEqual([T.half(g, True) for g in ("born3a", "born4h", "born4a-manbel")], ["off", "on", None])

    def test_second_day(self):
        groups = [f"born{n}{s}" for n in range(3, 18) for s in "ah"]
        # The rule changed over: one half gains it, one loses it. Each group a little different, as groups are: of two values
        # only, the middle one of nearly every shuffle is the same.
        gain = {g: (250 if T.half(g, True) == "on" else -250) + 10 * int(g[4:-1]) for g in groups}
        self.assertEqual(T.shuffled(gain, 2000, swap=True)[0], 500)
        self.assertEqual(T.verdict(T.shuffled(gain, 2000, swap=True), (0, 1, 1)), "better: seen towns last")
        self.assertEqual(T.verdict(T.shuffled(gain, 2000), (0, 1, 1)), "worse: the rule stays")      # read without --swap: the wrong way round

    def test_days(self):
        lines = ["23:59:58.1 INF Abel: lua: a", "00:00:01.1 INF Abel: lua: b", "23:59:59.9 INF Bea: lua: c", "00:00:02.1 INF Abel: lua: d",
                 "not a line", "12:00:00.1 INF Abel: lua: e", "11:59:59.1 INF Bea: lua: f"]
        days = [(at.day, text) for at, _, text in T.dated(lines, dt.date(2026, 12, 30))]
        self.assertEqual(days, [(29, "a"), (30, "b"), (29, "c"), (30, "d"), (30, "e"), (30, "f")])

    def test_rates_from_the_first_refusal_and_over_a_restart(self):
        lines = [stat("10:00:00", "Abel", 0, 0, 0), stat("11:00:00", "Abel", 9000, 5, 14400),       # before it: not counted
                 "11:30:00.000 INF Abel: lua: no ride to Darkshire but for the trial: one of ours saw an enemy player by it this hour",
                 stat("12:00:00", "Abel", 9000, 5, 28800), stat("13:00:00", "Abel", 11000, 6, 43200),
                 stat("13:10:00", "Abel", 0, 0, 0), stat("14:10:00", "Abel", 1000, 0, 14400),
                 stat("12:00:00", "Bea", 0, 0, 0), stat("13:00:00", "Bea", 7000, 0, 14400)]              # never refused
        day = dt.date(2026, 12, 30)
        start = dt.datetime(2026, 12, 30, 9)
        r = T.rates(T.dated(lines, day), start, start + dt.timedelta(days=1))
        self.assertEqual((r["xp"], r["deaths"], r["who"], r["hours"]), (1500, 0.5, 1, 2))
        self.assertIsNone(T.rates(T.dated(lines, day), start - dt.timedelta(days=1), start))

    def test_verdict(self):
        groups = [f"born{n}{s}" for n in range(3, 18) for s in "ah"]
        better = T.shuffled({g: (500 if T.half(g) == "on" else 0) + int(g[4:-1]) for g in groups}, 2000)
        none = T.shuffled({g: int(g[4:-1]) for g in groups}, 2000)
        flat = T.shuffled({g: 0 for g in groups}, 200)
        self.assertGreater(better[0], 400)
        self.assertEqual(T.verdict(better, none), "better: seen towns last")
        self.assertEqual(T.verdict(better, better), "worse: the rule stays")       # deaths rose too
        self.assertTrue(T.verdict(none, none).startswith("no verdict"))
        self.assertTrue(T.verdict(flat, flat).startswith("no verdict"))


if __name__ == "__main__":
    unittest.main()
