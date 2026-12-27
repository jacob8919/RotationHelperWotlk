"""Builds WoWSims APL JSON for Protection Warrior rotation variants.

The addon's priority (RotationHelper/APLs/Warrior_Protection.lua) written as a WoWSims
rotation, with one option per rule that was tried, so each can be measured alone.

  python3 aplgen.py <outdir> '{"name": {option: value, ...}, ...}' [targets]

writes one <name>.apl.json per variant (its options on top of the rotation as shipped),
plus "addon" (as shipped) and "wowsims" (WoWSims' default priority, kept in Defensive
Stance: see README). [targets] is the number of enemies the fight will have: WoWSims'
rotations can't count them, so the pack priority is chosen here.
"""
import json, os, sys

(SLAM, REVENGE, DEVASTATE, TCLAP, DEMO, CONC, SHOCKWAVE, HS, CLEAVE, REND, BLOCK, THROW, SHOUT,
 SHATTERING, DEMO_DEBUFF, DEFENSIVE, BERSERKER_RAGE, BLOODRAGE) = (
    47488, 57823, 47498, 47502, 25203, 12809, 46968, 47450, 47520, 47465, 2565, 57755, 47440,
    64382, 47437, 71, 18499, 2687)

def const(v): return {"const": {"val": str(v)}}
def sec(v): return const(f"{v}s")
def cmp(op, l, r): return {"cmp": {"op": op, "lhs": l, "rhs": r}}
def lt(l, r): return cmp("OpLt", l, r)
def le(l, r): return cmp("OpLe", l, r)
def gt(l, r): return cmp("OpGt", l, r)
def ge(l, r): return cmp("OpGe", l, r)
def AND(*v):
    v = [x for x in v if x is not None]
    return None if not v else v[0] if len(v) == 1 else {"and": {"vals": v}}
def OR(*v):
    v = [x for x in v if x is not None]
    return v[0] if len(v) == 1 else {"or": {"vals": v}}
def NOT(v): return {"not": {"val": v}}
fight_left = {"remainingTime": {}}
fight_time = {"currentTime": {}}
rage = {"currentRage": {}}
def spell(id, tag=None): return {"spellId": {"spellId": id, **({"tag": tag} if tag else {})}}
def dot(id): return {"dotIsActive": spell(id)}
def dot_left(id): return {"dotRemainingTime": spell(id)}
def cd_left(id): return {"spellTimeToReady": spell(id)}
def ready(id): return {"spellIsReady": spell(id)}
def aura(id): return {"auraId": {"spellId": id}}
def up(id): return {"auraIsActive": aura(id)}
def target_aura_refresh(id, overlap):
    return {"auraShouldRefresh": {"auraId": {"spellId": id}, "maxOverlap": sec(overlap)}}
def self_aura_refresh(id, overlap):
    return {"auraShouldRefresh": {"sourceUnit": {"type": "Self"}, "auraId": {"spellId": id}, "maxOverlap": sec(overlap)}}

def act(a, cond=None):
    if cond is not None: a["condition"] = cond
    return {"action": a}
def cast(id, cond=None, tag=None): return act({"castSpell": spell(id, tag)}, cond)

DEFAULTS = dict(
    # The GCD abilities on one enemy, highest first (see LINES below).
    order=["conc", "slam", "revenge", "tclap", "demo", "shockwave", "shout", "devastate"],
    # ...and from aoe_at enemies, where Thunder Clap goes on cooldown.
    aoe_order=["tclap", "shockwave", "revenge", "conc", "slam", "shout", "demo", "devastate"],
    aoe_at=2,            # None: one priority for any number of enemies
    hs_rage=40,          # Heroic Strike on the next swing from this much rage (None: never)
    cleave_at=2,         # Cleave instead of Heroic Strike from this many enemies (None: never)
    cleave_rage=40,
    tclap="refresh",     # Thunder Clap on one enemy: "refresh" (its debuff is running out), "cd" (on
                         # cooldown), "rend" (its debuff or the Rend it spreads is running out)
    debuff_left=3,       # Thunder Clap and Demoralizing Shout are refreshed with this little left
    rend_left=3,         # for tclap="rend": Rend has this little left
    demo=True,           # Demoralizing Shout when it's running out
    block="cd",          # Shield Block: "cd" (on cooldown), "slam" (when Shield Slam is ready), None
    min_rage={},         # {"line": rage}: that line only with this much rage
    bloodrage=True,      # Bloodrage on cooldown
)
# WoWSims' default priority (ui/protection_warrior/apls/default.apl.json).
WOWSIMS = dict(DEFAULTS, order=["slam", "revenge", "shout", "tclap", "demo", "devastate"], aoe_at=None,
               hs_rage=30, cleave_at=None, debuff_left=2)

def addon(o=None, targets=1):
    o = dict(DEFAULTS, **(o or {}))
    aoe = bool(o["aoe_at"]) and targets >= o["aoe_at"]
    lines = [
        # WoWSims' Shattering Throw needs Battle Stance and leaves the tank there (no Revenge,
        # no Shield Block): naming it here keeps the sim from using it.
        cast(SHATTERING, lt(fight_time, sec(-100))),
        cast(DEFENSIVE, NOT(up(DEFENSIVE))),
    ]
    if o["block"] == "slam":
        lines.append(cast(BLOCK, ready(SLAM)))
    elif o["block"] is None:
        lines.append(cast(BLOCK, lt(fight_time, sec(-100))))
    if not o["bloodrage"]:
        lines.append(cast(BLOODRAGE, lt(fight_time, sec(-100))))
    if o["cleave_at"] and targets >= o["cleave_at"]:
        lines.append(cast(CLEAVE, ge(rage, const(o["cleave_rage"])), tag=1))
    elif o["hs_rage"] is not None:
        lines.append(cast(HS, ge(rage, const(o["hs_rage"])), tag=1))
    lines.append(act({"autocastOtherCooldowns": {}}))

    tclap_cond = {
        "refresh": target_aura_refresh(TCLAP, o["debuff_left"]),
        "cd": None,
        "rend": OR(target_aura_refresh(TCLAP, o["debuff_left"]), NOT(dot(REND)), lt(dot_left(REND), sec(o["rend_left"]))),
    }["cd" if aoe else o["tclap"]]
    LINES = {
        "slam": (SLAM, None),
        "revenge": (REVENGE, None),
        "conc": (CONC, None),
        "shockwave": (SHOCKWAVE, None),
        "devastate": (DEVASTATE, None),
        "shout": (SHOUT, self_aura_refresh(SHOUT, 3)),
        "tclap": (TCLAP, tclap_cond),
        "demo": (DEMO, target_aura_refresh(DEMO_DEBUFF, o["debuff_left"])) if o["demo"] else None,
        "rend": (REND, NOT(dot(REND))),
        "throw": (THROW, None),
    }
    for key in (o["aoe_order"] if aoe else o["order"]):
        line = LINES[key]
        if not line: continue
        id, cond = line
        if key in o["min_rage"]: cond = AND(cond, ge(rage, const(o["min_rage"][key])))
        lines.append(cast(id, cond))
    return {"type": "TypeAPL",
            "prepullActions": [{"action": {"castSpell": spell(SHOUT)}, "doAtValue": const("-10s")}],
            "priorityList": lines}

if __name__ == "__main__":
    outdir = sys.argv[1]
    variants = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
    targets = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    variants["addon"] = {}
    variants["wowsims"] = WOWSIMS
    for name, opts in variants.items():
        with open(os.path.join(outdir, name + ".apl.json"), "w") as f:
            json.dump(addon(opts, targets), f)
