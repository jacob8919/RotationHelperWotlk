# Spec roadmap

Every WotLK 3.3.5a DPS spec, what it needs from the engine, and a suggested order.
Enhancements planned before more specs (fight review, simulator, ...) are in [ROADMAP.md](ROADMAP.md).
Tick a spec off when it has a default APL, scenario tests, and has been checked in game.

How to add one: [ADDING_A_SPEC.md](ADDING_A_SPEC.md). What to check in game: [TESTING.md](TESTING.md).

## Engine features the specs need

Most specs need something the engine doesn't do yet. Each feature is built once and shared.

| # | Feature | Needed by | Notes |
|---|---|---|---|
| E1 | **Mana costs** (done) | most non-DK specs | `mana = <% of base mana>` in class data; the client's real cost is used in game. No regen in the prediction (abilities can add some, e.g. Divine Plea); the simulator has `simPower.regen`. |
| E2 | **Cast times and channels** (done: `castTime`/`channel`, haste from `hasteProbe`, instants only while moving; channels aren't clipped) | all casters | A cast delays the next action by its cast time (hasted), not the GCD. Channels (Mind Flay, Arcane Missiles) likewise. |
| E3 | **Rage** (done) | Warrior | Costs like runic power; rage income can't be predicted, so no regen. |
| E4 | **"On next swing" abilities** (done) | Warrior | Heroic Strike and Cleave are off-GCD queued attacks; recommend them alongside the GCD ability. |
| E5 | **Energy regen + combo points** (done: `energyRegen`, `energyBoosts`, `comboGain` / `finisher`) | Rogue, Cat | Energy comes back at 10/s: `ReadyAt` must predict when there's enough. Finishers use combo points. |
| E6 | **Buff stacks as a resource** (done: `buff.X.stack`, stacking procs in the simulator) | Enhancement, Arcane, others | Maelstrom Weapon (5 stacks = instant cast), Arcane Blast stacks, Sudden Death, etc. |
| E7 | **DoT refresh rules** (done with `action.X.cast_time`; tick-aware clipping not modelled) | Affliction, Shadow, Balance, Feral | Refresh at the right time without clipping the last tick; haste-dependent tick times. |
| E8 | **Pets, totems, forms** (totems and stances done; pets partly: `pet.alive`) | Hunter, Warlock, Shaman, Druid | Pet active/abilities, totems up, current form (`GetShapeshiftForm()`). |
| E9 | **Auto Shot timing** (done: `autoShot`, `avoidAutoClip`, `auto_shot.remains`) | Hunter | Steady Shot shouldn't clip Auto Shot; needs the ranged swing timer. |

## Specs

Legend: role · power · engine features needed · notes.

### Death Knight — runes + runic power (engine complete)

- [x] **Frost** (DPS) · done
- [ ] **Unholy** (DPS) · implemented in 1.1.0, waiting on an in-game check · Scourge Strike, Desolation, Ghoul Frenzy, Summon Gargoyle, Bone Shield.
- [ ] **Blood** (DPS or tank) · implemented in 1.14.0, waiting on an in-game check · Heart Strike, Death Strike, Dancing Rune Weapon, Hysteria; in Frost Presence a tank list with Rune Strike (new: `reactive` abilities), Rune Tap and Vampiric Blood by `health.pct`.

### Paladin — mana

- [ ] **Retribution** (DPS) · E1 · implemented in 1.16.0 (mana costs, variants for Judgement, `target.type.X`, group auras for seals), waiting on an in-game check · Famous "first come, first served" priority (Judgement, Divine Storm, Crusader Strike, Consecration, Exorcism with Art of War, Hammer of Wrath). The best first non-DK spec: only needs mana costs.
- [ ] **Protection** (tank) · E1 · implemented in 1.45.0, waiting on an in-game check · The 969 rotation as in WoWSims: Shield of Righteousness and Hammer of the Righteous 3 seconds apart, Holy Shield, Consecration and Judgement between them; Divine Plea and Righteous Fury kept up, Avenger's Shield on the pull, Divine Protection by `health.pct` (blocked by Forbearance, a debuff on yourself).

### Warrior — rage

- [ ] **Fury** (DPS) · E3, E4 · implemented in 1.17.0 (rage income learned in combat, `nextSwing` abilities, stances), waiting on an in-game check · Bloodthirst, Whirlwind, Slam with Bloodsurge, Heroic Strike rage dumping.
- [ ] **Arms** (DPS) · E3, E4 · implemented in 1.18.0 (stance requirements, `usableWith` for Taste for Blood, per-spec review debuffs), waiting on an in-game check · Mortal Strike, Overpower, Execute and Sudden Death, Rend upkeep.
- [ ] **Protection** (tank) · E3, E4 · implemented in 1.48.0 for Whitemane's reworked tree (`target.boss`, Sword and Board through `freeWith`, an interrupt per spec), waiting on an in-game check · Concussion Blow first on bosses (seven times the damage there on Whitemane), Shield Slam, Revenge, Thunder Clap and Demoralizing Shout kept up, Shockwave, Devastate; Cleave and Thunder Clap on cooldown from 2 enemies; Shield Block on cooldown, Last Stand and Shield Wall by `health.pct`.

### Shaman — mana

- [ ] **Enhancement** (DPS) · E1, E6, E8 · implemented in 1.19.0 (totems, shared shock cooldown, stacking procs in the simulator, imbue checklist), waiting on an in-game check · Stormstrike, Lava Lash, shocks, Maelstrom Weapon at 5 stacks, Magma Totem, Shamanistic Rage.
- [ ] **Elemental** (DPS) · E1, E2, E7 · implemented in 1.25.0, waiting on an in-game check · Flame Shock upkeep, Lava Burst, Chain Lightning, Lightning Bolt, Thunderstorm.

### Rogue — energy + combo points

- [ ] **Combat** (DPS) · E5 · implemented in 1.27.0, waiting on an in-game check · Slice and Dice upkeep, Rupture, Sinister Strike, Killing Spree, Adrenaline Rush.
- [ ] **Assassination** (DPS) · E5 · implemented in 1.28.0, waiting on an in-game check · Mutilate, Envenom with Hunger for Blood and SnD upkeep.
- [ ] **Subtlety** (DPS) · E5 · implemented in 1.33.0 (combo-point procs in the simulator for Honor Among Thieves), waiting on an in-game check · Hemorrhage and Honor Among Thieves; rarely played for PvE.

### Druid

- [ ] **Feral, cat** (DPS) · E5, E7, E8 · implemented in 1.29.0 (free/scaled costs: Clearcasting, Berserk; per-spec GCD), waiting on an in-game check · Savage Roar, Rip, Rake, Mangle upkeep, Shred, Tiger's Fury, Berserk. The hardest melee rotation. Tuned with WoWSims (2026-10-11) and again on Whitemane's fork in 1.49.0 (Clearcasting on Shred at 5 points too, Embersoul, Rake on packs).
- [ ] **Balance** (DPS) · E1, E2, E7 · implemented in 1.26.0 (`last.X` for the last Eclipse, proc cooldowns in the simulator), waiting on an in-game check · Eclipse (Wrath/Starfire switching), Moonfire and Insect Swarm upkeep, Starfall. Tuned with WoWSims in 1.47.0 (Moonfire by glyph and set bonus, potion in Lunar Eclipse, Hurricane count as a setting).

### Hunter — mana (focus only arrives in Cataclysm)

- [ ] **Marksmanship** (DPS) · E1, E2, E9 · implemented in 1.30.0, waiting on an in-game check · Serpent Sting, Chimera Shot, Aimed Shot, Steady Shot around Auto Shot.
- [ ] **Survival** (DPS) · E1, E2, E9 · implemented in 1.31.0 (`ignoreCooldownWith` for Lock and Load), waiting on an in-game check · Explosive Shot with Lock and Load, Black Arrow, Serpent Sting.
- [ ] **Beast Mastery** (DPS) · E1, E2, E8, E9 · implemented in 1.32.0, waiting on an in-game check · Kill Command, Bestial Wrath, pet focus.

### Mage — mana

- [ ] **Fire** (DPS) · E1, E2, E6 · implemented in 1.21.0 (`instantWith` for Hot Streak, `castTimeFn`), waiting on an in-game check · Fireball, Hot Streak (instant Pyroblast), Living Bomb upkeep, Scorch debuff.
- [ ] **Arcane** (DPS) · E1, E2, E6 · implemented in 1.22.0 (state-dependent costs and cast times, debuffs on yourself), waiting on an in-game check · Arcane Blast stacking and mana management, Missile Barrage, Arcane Power.
- [ ] **Frost** (DPS) · E1, E2 · implemented in 1.34.0 (`usesStack` for Fingers of Frost), waiting on an in-game check · Frostbolt, Fingers of Frost, Brain Freeze; mostly PvP in WotLK.

### Warlock — mana

- [ ] **Affliction** (DPS) · E1, E2, E7 · implemented in 1.23.0, waiting on an in-game check · Haunt, Corruption, Unstable Affliction, Curse of Agony, Drain Soul execute.
- [ ] **Destruction** (DPS) · E1, E2, E7 · implemented in 1.24.0 (Backdraft charges via `fx.ConsumeStack`), waiting on an in-game check · Immolate, Conflagrate, Chaos Bolt, Incinerate, Backdraft.
- [ ] **Demonology** (DPS) · E1, E2, E7, E8 · implemented in 1.35.0, waiting on an in-game check · Metamorphosis, Decimation (Soul Fire), Molten Core (Incinerate).

### Priest — mana

- [ ] **Shadow** (DPS) · E1, E2, E7 · implemented in 1.20.0, waiting on an in-game check · Vampiric Touch, Shadow Word: Pain, Devouring Plague upkeep, Mind Blast, Mind Flay filler, Shadowfiend. Tuned with WoWSims in 1.46.0 (Vampiric Touch timing, Shadowfiend on cooldown, Mind Sear from 3 enemies).

## Suggested order

1. **Unholy DK** (done), **Blood DK** (done; needed reactive abilities and `health.pct`).
2. **E1 mana costs** (done) → **Retribution Paladin** (done).
3. **E3 + E4 rage** (done) → **Fury** (done), **Arms** (done).
4. **E6 stacks + E8 totems** (done) → **Enhancement Shaman** (done).
5. **E2 cast times + E7 DoTs** (done) → **Shadow Priest** (done), then the other casters (Fire Mage (done), Arcane Mage (done),
   Affliction (done)/Destruction (done) Warlock, Elemental (done), Balance (done)).
6. **E5 energy + combo points** (done) → **Combat** (done)/**Assassination Rogue** (done), then **Feral cat** (done).
7. **E9 Auto Shot timing** (done) → **Hunters** (done).
8. Niche specs: Subtlety Rogue (done), Frost Mage (done), Demonology Warlock (done).

Every DPS spec now has a default rotation (1.35.0). What's left is checking them in game: tick a
spec off here once it has been played with and adjusted.

## Out of scope for now: tanks and healers

The list covers DPS specs only, to start.

- **Tanks**: Protection Paladin (1.45.0) and Protection Warrior (1.48.0) have their own rotations,
  Blood Death Knight switches to a tank list in Frost Presence, and the Feral rotation to the bear
  lists in Bear Form.
- **Healers** (Holy Paladin, Restoration Shaman, Restoration Druid, Discipline and Holy Priest)
  are out of scope. Healing depends on the raid's health, not on a priority of your own
  resources, so a "press this next" helper doesn't fit. Hekili doesn't support healers either.
