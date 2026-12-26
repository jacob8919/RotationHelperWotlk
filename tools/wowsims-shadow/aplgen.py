"""Builds WoWSims APL JSON for Shadow Priest rotation variants.

The addon's priority (RotationHelper/APLs/Priest_Shadow.lua) written as a WoWSims
rotation, with one option per rule that was tried, so each can be measured alone.

  python3 aplgen.py <outdir> '{"name": {option: value, ...}, ...}' [targets]

writes one <name>.apl.json per variant (its options on top of the rotation as shipped),
plus "addon" (as shipped) and "addon_original" (before the tuning of 2026-12-26).
WoWSims has no "number of enemies" the way the addon counts them, so the list for
several enemies is chosen here, from `targets`.
"""
import json, os, sys

VT, SWP, DP, MB, MF, SWD, FIEND, DISPERSION, FOCUS, WEAVING, SEAR = (
    48160, 48125, 48300, 48127, 48156, 48158, 34433, 47585, 14751, 15258, 53023)

def const(v): return {"const": {"val": str(v)}}
def sec(v): return const(f"{v}s")
def cmp(op, l, r): return {"cmp": {"op": op, "lhs": l, "rhs": r}}
def lt(l, r): return cmp("OpLt", l, r)
def le(l, r): return cmp("OpLe", l, r)
def gt(l, r): return cmp("OpGt", l, r)
def ge(l, r): return cmp("OpGe", l, r)
def AND(*v): return {"and": {"vals": [x for x in v if x is not None]}}
def OR(*v): return {"or": {"vals": list(v)}}
def NOT(v): return {"not": {"val": v}}
def math(op, l, r): return {"math": {"op": op, "lhs": l, "rhs": r}}
def add(l, r): return math("OpAdd", l, r)
def sub(l, r): return math("OpSub", l, r)
def mul(l, r): return math("OpMul", l, r)
fight_left = {"remainingTime": {}}
fight_time = {"currentTime": {}}
mana_pct = {"currentManaPercent": {}}
gcd_left = {"gcdTimeToReady": {}}
TRUE = ge(fight_left, sec(0))
def spell(id): return {"spellId": {"spellId": id}}
def dot(id): return {"dotIsActive": spell(id)}
def dot_left(id): return {"dotRemainingTime": spell(id)}
def cast_time(id): return {"spellCastTime": spell(id)}
def cd_left(id): return {"spellTimeToReady": spell(id)}
def channeling(id): return {"spellIsChanneling": spell(id)}
def stacks(id): return {"auraNumStacks": {"auraId": {"spellId": id}}}
def buff(id): return {"auraIsActive": {"auraId": {"spellId": id}}}
# Mind Flay's channel: 3 seconds with haste, i.e. two Mind Blast casts.
mf_time = mul(cast_time(MB), const(2))

def act(a, cond=None):
    if cond is not None: a["condition"] = cond
    return {"action": a}
def cast(id, cond=None): return act({"castSpell": spell(id)}, cond)
def wait(duration, cond=None): return act({"wait": {"duration": duration}}, cond)
def channel(id, interrupt, cond=None):
    return act({"channelSpell": {"spellId": {"spellId": id}, "interruptIf": interrupt}}, cond)
potion = {"castSpell": {"spellId": {"otherId": "OtherActionPotion"}}}

# Every rotation gets the same pull (WoWSims' own): a potion and Vampiric Touch cast so
# that it lands as the fight starts, trinkets and racials on cooldown, a second potion
# after a minute.
def apl(lines, prepull_vt=True):
    return {"type": "TypeAPL",
            "prepullActions": [
                {"action": dict(potion), "doAtValue": const("-1s")}] + ([
                {"action": {"castSpell": spell(VT)}, "doAtValue": const("-0.97s")}] if prepull_vt else []),
            "priorityList": [
                act({"autocastOtherCooldowns": {}}, ge(fight_time, sec(1))),
                act(dict(potion), ge(fight_time, sec(61)))] + lines}

DEFAULTS = dict(
    fiend="cd",          # Shadowfiend: "mana" (below 50% mana), "cd" (on cooldown, first), "after_vt", "after_dp" or "filler" (on cooldown, lower in the list)
    vt_slack=0,          # Vampiric Touch when it has under its cast time + this left
    vt_wait=None,        # ...or wait up to this long for that moment, rather than start a Mind Flay
    vt_ttd=6,            # not on a target dying sooner than this
    dp="mf",             # Devouring Plague: "mf" (it would run out during a Mind Flay) or a number (seconds left)
    dp_wait=None,        # wait up to this long for Devouring Plague to run out
    dp_ttd=8,
    dp_end=None,         # a last Devouring Plague with under this much fight left (its instant damage)
    mb=True,             # Mind Blast on cooldown; a number: only while its cast takes at least that long
    swp_stacks=None,     # Shadow Word: Pain only with this many Shadow Weaving stacks (3 with under `swp_short` left)
    swp_short=75,
    swp_first=False,     # Shadow Word: Pain above Vampiric Touch and Devouring Plague
    focus=False,         # Inner Focus on cooldown, on a Mind Flay with 5 Shadow Weaving stacks
    swd_end=None,        # Shadow Word: Death with under this much fight left
    mb_wait=None,        # wait up to this long for Mind Blast's cooldown rather than start a Mind Flay
    mb_first=False,      # Mind Blast above the DoT refreshes
    swd=None,            # Shadow Word: Death as a filler: "cd" (on cooldown) or a health % (below it)
    prepull_vt=True,     # Vampiric Touch cast before the pull, landing as the fight starts
    filler="mf",         # "sear": Mind Sear instead of Mind Flay (several enemies)
    skip=(),             # lines left out, of "dp", "vt", "swp"
    aoe_at=3,            # from this many enemies: Mind Sear instead of Mind Flay and Mind Blast...
    aoe_dots=dict(vt=5, dp=5, swp=4),   # ...and each DoT on the target only up to this many enemies
)
ORIGINAL = dict(fiend="mana", vt_slack=1, aoe_at=4, aoe_dots=dict(vt=99, dp=0, swp=99))

def addon(o=None, targets=1):
    o = dict(DEFAULTS, **(o or {}))
    if targets >= o["aoe_at"]:
        original = o["aoe_dots"] == ORIGINAL["aoe_dots"]
        o.update(filler="sear", mb=False, vt_slack=0, dp=0,
                 skip=[k for k, most in o["aoe_dots"].items() if targets > most])
        if original: o["vt_slack"] = -0.001   # it was "less than the cast time"
    lines = []
    if o["fiend"] == "mana":
        lines.append(cast(FIEND, lt(mana_pct, const("50%"))))
    elif o["fiend"] == "cd":
        lines.append(cast(FIEND))
    lines.append(cast(DISPERSION, lt(mana_pct, const("10%"))))
    if o["dp_end"] is not None:
        lines.append(cast(DP, le(fight_left, sec(o["dp_end"]))))

    swp_cond = AND(NOT(dot(SWP)), gt(fight_left, sec(6)))
    if o["swp_stacks"]:
        swp_cond = AND(NOT(dot(SWP)), OR(
            AND(ge(stacks(WEAVING), const(o["swp_stacks"])), ge(fight_left, sec(o["swp_short"]))),
            AND(ge(stacks(WEAVING), const(min(3, o["swp_stacks"]))), lt(fight_left, sec(o["swp_short"])),
                gt(fight_left, sec(6)))))
    swp = cast(SWP, swp_cond)
    if o["swp_first"]: lines.append(swp)

    mb_line = None
    if o["mb"] is True:
        mb_line = cast(MB)
    elif o["mb"]:
        mb_line = cast(MB, ge(cast_time(MB), sec(o["mb"])))
    if mb_line and o["mb_first"]: lines.append(mb_line)
    if "vt" not in o["skip"]: lines.append(cast(VT, AND(lt(dot_left(VT), add(cast_time(VT), sec(o["vt_slack"]))) if o["vt_slack"]
                              else le(dot_left(VT), cast_time(VT)),
                              gt(fight_left, sec(o["vt_ttd"])))))
    if o["fiend"] == "after_vt":
        lines.append(cast(FIEND))
    if o["dp"] == "mf":
        dp_due = lt(dot_left(DP), mf_time)
    elif o["dp"] == 0:
        dp_due = NOT(dot(DP))
    else:
        dp_due = lt(dot_left(DP), sec(o["dp"]))
    if "dp" not in o["skip"]: lines.append(cast(DP, AND(dp_due, gt(fight_left, sec(o["dp_ttd"])))))
    if o["fiend"] == "after_dp":
        lines.append(cast(FIEND))
    if mb_line and not o["mb_first"]: lines.append(mb_line)
    if not o["swp_first"] and "swp" not in o["skip"]: lines.append(swp)
    if o["swd"] == "cd":
        lines.append(cast(SWD))
    elif o["swd"]:
        lines.append(cast(SWD, {"isExecutePhase": {"threshold": "E%d" % o["swd"]}}))
    if o["swd_end"] is not None:
        lines.append(cast(SWD, le(fight_left, sec(o["swd_end"]))))
    if o["fiend"] == "filler":   # once the DoTs and Mind Blast are out
        lines.append(cast(FIEND))
    if o["focus"]:
        lines.append(act({"strictSequence": {"actions": [
            {"castSpell": spell(FOCUS)}, {"castSpell": spell(MF)}]}}, ge(stacks(WEAVING), const(5))))
    # Waiting a moment for a DoT about to run out beats starting a Mind Flay, which
    # can't be cut before its second tick.
    if o["dp_wait"]:
        lines.append(wait(dot_left(DP), AND(dot(DP), le(dot_left(DP), sec(o["dp_wait"])),
                                              gt(fight_left, sec(o["dp_ttd"])))))
    if o["vt_wait"]:
        lines.append(wait(sub(dot_left(VT), cast_time(VT)),
                          AND(dot(VT), le(dot_left(VT), add(cast_time(VT), sec(o["vt_wait"]))),
                              gt(dot_left(VT), cast_time(VT)), gt(fight_left, sec(o["vt_ttd"])))))
    if o["mb_wait"] and mb_line:
        lines.append(wait(cd_left(MB), AND(gt(cd_left(MB), sec(0)), le(cd_left(MB), sec(o["mb_wait"])))))
    # Cut after any tick once the GCD is over, for whatever is above (as the addon does).
    lines.append(channel(SEAR if o["filler"] == "sear" else MF, TRUE))
    return apl(lines, o["prepull_vt"])

if __name__ == "__main__":
    outdir = sys.argv[1]
    variants = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
    targets = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    variants["addon"] = {}
    variants["addon_original"] = ORIGINAL
    for name, opts in variants.items():
        with open(os.path.join(outdir, name + ".apl.json"), "w") as f:
            json.dump(addon(opts, targets), f)
