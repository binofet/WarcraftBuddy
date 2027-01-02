# tools/neural

Python tools for neural brains. They need Python 3 with numpy and torch; the system `python3` has neither. On this machine, start with:

```bash
source <your-python-venv>/bin/activate   # any venv with PyTorch
```

On a machine with two GPUs, train and serve on GPU 0, the RTX 4090. Prefix commands with `CUDA_DEVICE_ORDER=PCI_BUS_ID CUDA_VISIBLE_DEVICES=0`, and run them under `nice`.

| File | What it does |
|---|---|
| `check.py <dbc>` | The tests for every file here. Runs in seconds on the CPU, with no game server. |
| `features.py` | Turns recorded or live observations into model inputs. |
| `model.py` | The policy network. |
| `train.py <recordings> <dbc> <out> [--hold-out N] [--leave-out list]` | Behaviour cloning of the Lua ability choice. Whole matches are held out. |
| `refusal.py <recordings> <dbc> <policy.pt> <out.pt> --hold-out N… [--also folder]` | The refusal head for `serve.py --refusal`: which presses will the server refuse? Scored on matches held out; withholds what it thinks likelier refused than a class's own presses are. |
| `serve.py <policy.pt> <dbc> <socket> [--minutes M]` | The advice service a character's brain asks (`brain input advice <socket>`). `--arms SEED --log <folder>`: on or off per life by coin, every choice logged; `--draw SHARE`: some choices drawn from the net's odds. `--quiet`: no advice on a tick where the net itself thinks a wait likelier than its choice; `--lead` with it: it says "wait" there, and class.lua then presses nothing of its rotation. |
| `arms.py` | The coin and the log behind `--arms`; `arms.read(folder)` gives the lives and the choices. |
| `lean.py <recordings> <log folder> <policy.pt> <dbc> <out.json>` | From such a run with drawn choices: which abilities paid more than usual in the 6 s after the press, as a push on the net's odds for `serve.py --lean`. Only what gains on matches held out. |
| `arms_run.py <folder> <recordings> <policy.pt> <dbc> --names FILE --matches N` | A whole run of advice by coin, unattended: service, recordings, stops for harm, everything switched off at the end. |
| `verdict.py <recordings> <log folder>` | What such a run shows: refusals and yield with advice against without, matches as the unit. `--deal SEED`: the same where nothing differs. |
| `paired.py <socket> --pairs a:b,c:d [--matches 12] [--swap 6]` | A paired advice window: one twin of each pair advised per whole match, roles swapped halfway, stop rules, advice off at the end. |
| `sightlabels.py <recordings> [--out d]` | Line of sight to every unit within 45 yd, per tick, labelled offline with `wb sights`, and scored against the server's sight refusals. |
| `reward.py <recordings>` | A reward for each tick, and the check of that reward against the battleground scoreboard. |

`dev/brain-checks/run.sh` and the C++ tests don't need this environment.
