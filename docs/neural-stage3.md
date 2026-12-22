# Neural brains, stage 3: past imitation

So far the net copies Lua. It picks Lua's spell 76% of the time on held-out matches, after the second round of training (PR 69); the model served today managed 63% on the same matches. Live on four mages, its presses were refused slightly less than Lua's: 10.2% and 10.3% against 12.0% and 11.8% in two runs. Its damage was −24% against Lua in the first run and +2% in the second, and neither difference is beyond chance. This plan is how to make it better than Lua, and how we would know. Nothing here runs without a PR of its own.

## 1. What "better than Lua" has to look like

Decided before the run, all of these on the same matches:

- **Primary measure:** damage plus healing per character-minute, the net against Lua, on the same class, with sides swapped every match.
- **Not worse than Lua:** refusal rate, deaths per hour, and the share of each match spent fighting. Each must be no more than 2 standard errors above Lua's figure (below it, for fight share).
- **The bar:** an improvement of 10% or more, with the 2-standard-error interval wholly above zero. Results are reported for each class, with the realm load noted.
- **Coverage:** at least three classes, including a healer. Four mages is not enough.

How many matches that takes:
- Today's design gives every advised character a whole match, so each match is one data point. With 5 matches each way, 2 standard errors came to about 30% of mean damage. This shrinks with the square root of the number of matches: 30% × √(5/n).
- To show +10% (2 SE of 10%): n = 5 × 3² = **45 matches each way, about 90 matches**, or roughly 33 hours of one group at 22 minutes a match.
- To show +20%: about 12 matches each way.
- **Fewer matches with a paired design:** in every match, advise one of each pair of like characters on each side, and swap at the next match. The two characters of a pair share the match, the map, the opponents and the realm load, so the match-to-match variation cancels. That variation is most of today's spread: the per-match SD of the Horde–Alliance difference was 3,817 against an SD of 2,938 for a single mage. I'll measure the paired SD from the first 6 paired matches and set the target n from it before going on. If pairing halves the SD, +10% needs about 12 matches each way.
- **Win rate:** the Horde has won every finished match today, so wins can't show anything yet. They become a secondary measure once the sides are even. Showing a shift from 50% to 60% wins takes about 100 matches.

## 2. Reward signals (from what we already record)

The recordings already carry everything a reward needs:
- combat events: damage and healing dealt and taken, including overkill and overheal;
- deaths;
- the scoreboard: killing blows, honorable kills, objectives;
- each press and how the server answered it.

| Signal | When | Weight to start |
|---|---|---|
| Damage dealt to players, overkill removed | each tick | 1 per 100 |
| Healing done, overheal removed | each tick | 1 per 100 |
| Our death | when it happens | −5 |
| Killing blow, honorable kill | when it happens | +2, +0.5 |
| Objective captured or defended (scoreboard change) | when it happens | +5, shared by the side |
| Press refused by the server | when it happens | −0.2 |
| Match won or lost | the end | ±10, shared by the side |

- **Discounting:** 0.99 a tick, which is a half-life of about 17 s. The win/loss term gets its own longer horizon.
- **Checking the reward before using it:** fit it on hours a–b and check that it ranks Lua's own matches the way the scoreboard does. If it doesn't, change the weights before training anything on it.
- **Credit:** for each character for its own presses; objectives and wins are shared by the side.

## 3. Learning: offline first, live second

1. **Offline RL on the recordings.** Use implicit Q-learning or advantage-weighted regression on the transformer we have, starting from the cloned policy. The training data is the Lua presses and the advised presses with their outcomes, and the leave-out list stays.
   - Success test: on held-out matches the new policy agrees with Lua at least 60% of the time, so it hasn't drifted into strange play. Its estimated advantage must also be positive on the rows where it disagrees with Lua.
   - This step needs no live time.
2. **Live comparison** with the paired design from section 1, on a lab group, with Lua kept for everything the net doesn't decide.
3. **Self-play between factions.** Only after step 2 shows the net is no worse:
   - Both sides advised, by two different versions: today's best against a challenger.
   - Versions are rated by match outcome on Elo, keeping the earlier versions in the pool so a challenger can't win by beating only the newest.
   - A challenger is promoted only when it beats the current best over the number of matches section 1 calls for.
   - Lua stays as a fixed opponent in the pool, so every rating is tied back to the same yardstick.

## 4. Inference for hundreds of characters

- **Today:** one service took 4 characters at 4 Hz (59,000 answers) with mean batch time 1.0 ms and slowest 31 ms, using 72 s of CPU over 2 hours.
- **Replay test:** 30 characters gave p50 6.3 ms and max 8.5 ms.
- **For 300 characters:** 1,200 requests a second arrive as 2–3 batches of 100–500 every 250 ms. The 720k-parameter model on GPU 0 handles a batch of 512 in a few milliseconds, so one service covers it. CPU should be about 1 core, mostly unpacking datagrams, which can move to numpy-vectorised parsing.
- **Steps:**
  1. A load test replaying 300 recorded characters before any live use.
  2. Drop the batch-gather wait when a batch is full.
  3. One service for each realm, not for each group.
  4. If CPU climbs, distil to a smaller model (about 200k parameters) or run it under TorchScript.
  5. Keep every answer under 50 ms, so it arrives inside the 250 ms tick with room to spare.

## 5. Order of PRs

1. The reward function and its check against the scoreboard (offline).
2. The paired live design in the driver, and its first 6 matches to measure the paired SD.
3. Offline RL training and its held-out checks.
4. The 300-character serve load test.
5. Self-play: the version pool and the rating.

Each PR is small, each has a focused test, and each report says what was run and what wasn't.
