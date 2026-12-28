"""One small transformer over ourselves, the units in view and our spells. It
scores each spell (or none) and, for a spell, each target."""
import torch
from torch import nn

SIZES = dict(self_x=28, unit_x=23, spell_x=13)


def sizes(sight=False):
    return dict(SIZES, unit_x=SIZES["unit_x"] + 2 * bool(sight))


class Policy(nn.Module):
    def __init__(self, names, width=128, layers=3, heads=4, drop=0.1, sizes=SIZES):
        super().__init__()
        self.name = nn.Embedding(names, width, padding_idx=0)
        self.cls = nn.Embedding(16, width)
        self.kind = nn.Parameter(torch.randn(3, width) * 0.02)
        self.aura_x = nn.Linear(4, width)
        self.self_in, self.unit_in, self.spell_in = (nn.Sequential(nn.Linear(sizes[k], width), nn.GELU(), nn.Linear(width, width))
                                                     for k in ("self_x", "unit_x", "spell_x"))
        layer = nn.TransformerEncoderLayer(width, heads, width * 4, drop, "gelu", batch_first=True, norm_first=True)
        self.body = nn.TransformerEncoder(layer, layers, enable_nested_tensor=False)
        self.norm = nn.LayerNorm(width)
        self.none = nn.Linear(width, 1)
        self.button = nn.Linear(width, 1)
        self.ask, self.answer = nn.Linear(width, width), nn.Linear(width, width)
        self.width = width

    def auras(self, name, x):
        there = (name != 0).unsqueeze(-1)
        return (torch.tanh(self.name(name) + self.aura_x(x)) * there).sum(-2) / 4

    def tokens(self, b):
        """What the body makes of a frame: (batch, 1 + units + spells, width), and which of them are empty."""
        me = self.self_in(b["self_x"]) + self.cls(b["cls"]) + self.auras(b["self_aura"], b["self_aura_x"])
        units = self.unit_in(b["unit_x"]) + self.cls(b["unit_cls"]) + self.auras(b["unit_aura"], b["unit_aura_x"])
        spells = self.spell_in(b["spell_x"]) + self.name(b["spell_name"])
        x = torch.cat([(me + self.kind[0]).unsqueeze(1), units + self.kind[1], spells + self.kind[2]], 1)
        hide = torch.cat([torch.zeros_like(b["unit_mask"][:, :1]), ~b["unit_mask"], ~b["spell_mask"]], 1)
        return self.norm(self.body(x, src_key_padding_mask=hide)), hide

    def forward(self, b):
        x, hide = self.tokens(b)
        n = b["unit_x"].shape[1]
        own, spells = x[:, :1 + n], x[:, 1 + n:]
        buttons = torch.cat([self.none(x[:, 0]), self.button(spells).squeeze(-1).masked_fill(~b["spell_mask"], -1e9)], 1)
        targets = self.ask(spells) @ self.answer(own).transpose(1, 2) / self.width ** 0.5
        return buttons, targets.masked_fill(hide[:, None, :1 + n], -1e9)   # (batch, 65), (batch, 64 spells, 25)


class Refusal(Policy):
    """Will the server refuse this press? The policy's body, and a head over ourselves, the spell and the target
    (target 0: ourselves or nobody; i + 1: unit i). Trained on presses and what the server answered them."""

    def __init__(self, names, **more):
        super().__init__(names, **more)
        self.head = nn.Sequential(nn.Linear(3 * self.width, self.width), nn.GELU(), nn.Linear(self.width, 1))

    def refuse(self, b, slot, target):
        """A logit per row for spell slot `slot` (from 0) pressed at `target`."""
        x, _ = self.tokens(b)
        row = torch.arange(len(x), device=x.device)
        return self.head(torch.cat([x[row, 0], x[row, 1 + b["unit_x"].shape[1] + slot], x[row, target]], 1)).squeeze(-1)

    def refuse_each(self, b, targets):
        """A logit for every spell slot, each pressed at its own target: (batch, slots)."""
        x, _ = self.tokens(b)
        spells = x[:, 1 + b["unit_x"].shape[1]:]
        at = x.gather(1, targets[:, :, None].expand(-1, -1, x.shape[2]))
        return self.head(torch.cat([x[:, :1].expand_as(spells), spells, at], 2)).squeeze(-1)
