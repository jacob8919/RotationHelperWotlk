"""Builds WoWSims APL JSON for Balance Druid rotation variants.

The addon's priority (RotationHelper/APLs/Druid_Balance.lua) written as a WoWSims
rotation, with one option per rule that was tried, so each can be measured alone.

  python3 aplgen.py <outdir> '{"name": {option: value, ...}, ...}' [targets] [gear] [glyphs]

writes one <name>.apl.json per variant (its options on top of the rotation as shipped),
plus "addon" (as shipped) and "addon_original" (before the tuning of 2026-12-26).
`gear` (p1 to p4) and `glyphs` (balancecmp's -glyphs, if given) decide what the addon
reads from the character: the Glyph of Starfire, 2 pieces of Tier 9 (p3).
"""
import json, os, sys

WRATH, STARFIRE, MF, IS, STARFALL, TREANTS, HURRICANE, TYPHOON, LUNAR, SOLAR, GLOVES = (
    48461, 48465, 48463, 48468, 53201, 65861, 48467, 61384, 48518, 48517, 54758)

def const(v): return {"const": {"val": str(v)}}
def sec(v): return const(f"{v}s")
def cmp(op, l, r): return {"cmp": {"op": op, "lhs": l, "rhs": r}}
def lt(l, r): return cmp("OpLt", l, r)
def le(l, r): return cmp("OpLe", l, r)
def gt(l, r): return cmp("OpGt", l, r)
def ge(l, r): return cmp("OpGe", l, r)
def AND(*v):
    v = [x for x in v if x is not None]
    return v[0] if len(v) == 1 else {"and": {"vals": v}}
def OR(*v):
    v = [x for x in v if x is not None]
    return v[0] if len(v) == 1 else {"or": {"vals": v}}
def NOT(v): return {"not": {"val": v}}
def math(op, l, r): return {"math": {"op": op, "lhs": l, "rhs": r}}
def add(l, r): return math("OpAdd", l, r)
fight_left = {"remainingTime": {}}
fight_time = {"currentTime": {}}
def spell(id): return {"spellId": {"spellId": id}}
def dot(id): return {"dotIsActive": spell(id)}
def dot_left(id): return {"dotRemainingTime": spell(id)}
def cast_time(id): return {"spellCastTime": spell(id)}
def aura(id): return {"auraId": {"spellId": id}}
# The player notices a proc a moment after it happens.
def up(id): return {"auraIsActiveWithReactionTime": aura(id)}
def left(id): return {"auraRemainingTime": aura(id)}
def icd(id): return {"auraInternalCooldown": aura(id)}
def icd_ready(id): return {"auraIcdIsReadyWithReactionTime": aura(id)}
BLOODLUST = {"auraIsActive": {"auraId": {"spellId": 2825, "tag": -1}}}

def act(a, cond=None):
    if cond is not None: a["condition"] = cond
    return {"action": a}
def cast(id, cond=None): return act({"castSpell": spell(id)}, cond)
potion = {"castSpell": {"spellId": {"otherId": "OtherActionPotion"}}}

DEFAULTS = dict(
    # Each DoT is cast when it's missing and one of these holds:
    #   lunar / solar: that Eclipse is up with more than this many seconds left (None: never in it)
    #   outside: no Eclipse is up
    #   dead: Lunar Eclipse is up but will be over before a Starfire lands
    # pos: "top" (above the Eclipse nukes) or "low" (below them)
    insect_swarm=dict(pos="top", lunar=0, solar=0, outside=True, dead=False),
    moonfire="auto",     # a rule like Insect Swarm's; None: never; "auto": Insect Swarm's rule, but only
                         # with the Glyph of Starfire or 2 pieces of Tier 9
    dot_ttd=8,           # no DoT on a target dying sooner than this
    mf_first=False,      # Moonfire above Insect Swarm
    filler="last",       # between Eclipses: "last" (Starfire after Lunar, else Wrath) or "icd" (Starfire while Lunar can't proc)
    lunar_min=None,      # Starfire for Lunar Eclipse only with this much of it left (then the filler takes over)
    starfall="top",      # "top", "low" (below the Eclipse nukes) or None
    treants=True,        # Force of Nature on cooldown
    potion="any",        # the potion: "lust" (Bloodlust or the last 30 s), "any" (or a Lunar Eclipse with 8 s left),
                         # and others tried: see below
    gloves="cd",         # Hyperspeed Accelerators: "cd" or "lunar"
    prepull=True,        # Wrath cast before the pull
    aoe=dict(hurricane=5),   # with several targets: {"hurricane": from how many, "typhoon": from how many}
)
ORIGINAL = dict(moonfire={}, potion="lust")
MOONFIRE = dict(pos="top", lunar=0, solar=0, outside=True, dead=False)
PHASE_GLYPHS = dict(p1="focus,insectswarm,starfall", p2="starfire,insectswarm,starfall",
                    p3="starfire,moonfire,starfall", p4="focus,insectswarm,starfall")

# What the addon's "auto" Moonfire setting sees on the character.
def moonfire_pays(gear, glyphs):
    glyphs = glyphs or PHASE_GLYPHS.get(gear, "")
    return "starfire" in glyphs.split(",") or gear == "p3"

def dot_line(id, rule, o):
    if rule is None: return None
    ok = []
    if rule.get("lunar") is not None: ok.append(AND(up(LUNAR), gt(left(LUNAR), sec(rule["lunar"]))))
    if rule.get("solar") is not None: ok.append(AND(up(SOLAR), gt(left(SOLAR), sec(rule["solar"]))))
    if rule.get("outside"): ok.append(AND(NOT(up(LUNAR)), NOT(up(SOLAR))))
    if rule.get("dead"): ok.append(AND(up(LUNAR), lt(left(LUNAR), cast_time(STARFIRE))))
    if not ok: return None
    return cast(id, AND(NOT(dot(id)), gt(fight_left, sec(o["dot_ttd"])), OR(*ok)))

def addon(o=None, targets=1, moonfire=True):
    o = dict(DEFAULTS, **(o or {}))
    if o["moonfire"] == "auto": o["moonfire"] = {} if moonfire else None
    if o["insect_swarm"] is not None: o["insect_swarm"] = dict(DEFAULTS["insect_swarm"], **o["insect_swarm"])
    if o["moonfire"] is not None: o["moonfire"] = dict(MOONFIRE, **o["moonfire"])
    lines = [
        act({"castSpell": {"spellId": {"spellId": 2825, "tag": -1}}}, gt(fight_time, sec(5))),
        act({"autocastOtherCooldowns": {}}),
    ]
    if o["treants"]: lines.append(cast(TREANTS))
    if o["gloves"] == "lunar": lines.append(cast(GLOVES, AND(up(LUNAR), gt(left(LUNAR), sec(8)))))
    if o["potion"] == "lunar":
        lines.append(act(dict(potion), AND(up(LUNAR), gt(left(LUNAR), sec(8)))))
    elif o["potion"] == "lunar_or_end":
        lines.append(act(dict(potion), OR(AND(up(LUNAR), gt(left(LUNAR), sec(8))), lt(fight_left, sec(30)))))
    elif o["potion"] == "lunar_no_lust":
        lines.append(act(dict(potion), OR(AND(up(LUNAR), gt(left(LUNAR), sec(8)), NOT(BLOODLUST)), lt(fight_left, sec(30)))))
    elif o["potion"] == "solar_any":
        lines.append(act(dict(potion), OR(BLOODLUST, AND(up(SOLAR), gt(left(SOLAR), sec(8))), lt(fight_left, sec(30)))))
    elif o["potion"] == "eclipse_any":
        lines.append(act(dict(potion), OR(BLOODLUST, AND(up(LUNAR), gt(left(LUNAR), sec(8))), AND(up(SOLAR), gt(left(SOLAR), sec(8))), lt(fight_left, sec(30)))))
    elif o["potion"] == "any":
        lines.append(act(dict(potion), OR(BLOODLUST, AND(up(LUNAR), gt(left(LUNAR), sec(8))), lt(fight_left, sec(30)))))
    else:
        lines.append(act(dict(potion), OR(BLOODLUST, lt(fight_left, sec(30)))))
    if o["starfall"] == "top": lines.append(cast(STARFALL))
    aoe = o["aoe"] or {}
    if aoe.get("typhoon") and targets >= aoe["typhoon"]: lines.append(cast(TYPHOON))
    if aoe.get("hurricane") and targets >= aoe["hurricane"]:
        lines.append(act({"channelSpell": {"spellId": {"spellId": HURRICANE}, "interruptIf": lt(fight_left, sec(0))}}))
    dots = [(IS, o["insect_swarm"]), (MF, o["moonfire"])]
    if o["mf_first"]: dots.reverse()
    for id, rule in dots:
        if rule and rule["pos"] == "top": lines.append(dot_line(id, rule, o))
    lunar = up(LUNAR)
    if o["lunar_min"] is not None: lunar = AND(lunar, gt(left(LUNAR), sec(o["lunar_min"])))
    lines.append(cast(STARFIRE, lunar))
    lines.append(cast(WRATH, up(SOLAR)))
    if o["starfall"] == "low": lines.append(cast(STARFALL))
    for id, rule in dots:
        if rule and rule["pos"] == "low": lines.append(dot_line(id, rule, o))
    if o["filler"] == "last":
        # The Eclipse that came last has the longer cooldown left.
        lines.append(cast(STARFIRE, gt(icd(LUNAR), icd(SOLAR))))
    else:
        lines.append(cast(STARFIRE, NOT(icd_ready(LUNAR))))
    lines.append(cast(WRATH))
    prepull = [{"action": dict(potion), "doAtValue": const("-1.5s")}]   # only if balancecmp has -prepot
    if o["prepull"]: prepull.append({"action": {"castSpell": spell(WRATH)}, "doAtValue": const("-1.5s")})
    return {"type": "TypeAPL", "prepullActions": prepull, "priorityList": [l for l in lines if l]}

if __name__ == "__main__":
    outdir = sys.argv[1]
    variants = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
    targets = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    gear = sys.argv[4] if len(sys.argv) > 4 else "p2"
    glyphs = sys.argv[5] if len(sys.argv) > 5 else ""
    variants["addon"] = {}
    variants["addon_original"] = ORIGINAL
    for name, opts in variants.items():
        with open(os.path.join(outdir, name + ".apl.json"), "w") as f:
            json.dump(addon(opts, targets, moonfire_pays(gear, glyphs)), f)
