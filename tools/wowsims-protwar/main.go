// Runs Protection Warrior rotations (APL JSON files) head to head with the
// same gear, talents, glyphs, buffs, enemies and seed, and prints threat per
// second (and the lowest enemy's share of it with several), damage, damage
// taken and casts per minute. The warrior tanks every enemy.
package main

import (
	"flag"
	"fmt"
	"math"
	"os"
	"sort"
	"strings"

	_ "github.com/wowsims/wotlk/sim/common"
	"github.com/wowsims/wotlk/sim/core"
	"github.com/wowsims/wotlk/sim/core/proto"
	"github.com/wowsims/wotlk/sim/core/stats"
	"github.com/wowsims/wotlk/sim/warrior/protection"
)

var names = map[int32]string{
	47488: "slam", 57823: "revenge", 47498: "devastate", 47502: "tclap", 25203: "demo", 12809: "conc",
	46968: "shockwave", 47450: "hs", 47520: "cleave", 47465: "rend", 2565: "block", 57755: "throw",
	47440: "shout", 2687: "bloodrage", 18499: "berserker",
}

var gearSets = map[string]string{
	"preraid": "preraid_balanced", "p1": "p1_balanced", "p2": "p2_survival", "p3": "p3", "p4": "p4",
}

var majorGlyphs = map[string]int32{
	"blocking":        int32(proto.WarriorMajorGlyph_GlyphOfBlocking),
	"vigilance":       int32(proto.WarriorMajorGlyph_GlyphOfVigilance),
	"devastate":       int32(proto.WarriorMajorGlyph_GlyphOfDevastate),
	"revenge":         int32(proto.WarriorMajorGlyph_GlyphOfRevenge),
	"heroicstrike":    int32(proto.WarriorMajorGlyph_GlyphOfHeroicStrike),
	"cleaving":        int32(proto.WarriorMajorGlyph_GlyphOfCleaving),
	"resonatingpower": int32(proto.WarriorMajorGlyph_GlyphOfResonatingPower),
	"shockwave":       int32(proto.WarriorMajorGlyph_GlyphOfShockwave),
	"sunderarmor":     int32(proto.WarriorMajorGlyph_GlyphOfSunderArmor),
	"rending":         int32(proto.WarriorMajorGlyph_GlyphOfRending),
}

func main() {
	gear := flag.String("gear", "p1", "gear set: preraid, p1, p2, p3, p4, or a gear set json")
	talents := flag.String("talents", "2500030023-302-0533512250000125210130112321", "talents (wowhead format; Whitemane's Protection tree on Whitemane's fork)")
	glyphs := flag.String("glyphs", "blocking,vigilance,devastate", "major glyphs: blocking, vigilance, devastate, revenge, heroicstrike, cleaving, resonatingpower, shockwave, sunderarmor, rending")
	targets := flag.Int("targets", 1, "number of enemies, all hitting the tank")
	hit := flag.Float64("hit", 65000, "each enemy's base melee damage before armor (65000: a 25-player raid boss; 12000: a heroic dungeon boss; 6000: trash)")
	swing := flag.Float64("swing", 1.5, "seconds between an enemy's swings")
	iters := flag.Int("iters", 3000, "iterations")
	dur := flag.Float64("dur", 180, "fight length, seconds")
	variation := flag.Float64("var", 15, "fight length +/- seconds")
	rage := flag.Float64("rage", 0, "starting rage")
	seed := flag.Int64("seed", 101, "random seed")
	detail := flag.Bool("detail", false, "also list every action's casts and threat")
	flag.Parse()

	protection.RegisterProtectionWarrior()
	if name, ok := gearSets[*gear]; ok {
		*gear = "ui/protection_warrior/gear_sets/" + name + ".gear.json"
	}

	g := &proto.Glyphs{
		Minor1: int32(proto.WarriorMinorGlyph_GlyphOfCharge),
		Minor2: int32(proto.WarriorMinorGlyph_GlyphOfThunderClap),
		Minor3: int32(proto.WarriorMinorGlyph_GlyphOfCommand),
	}
	slots := []*int32{&g.Major1, &g.Major2, &g.Major3}
	n := 0
	for _, name := range strings.Split(*glyphs, ",") {
		id, ok := majorGlyphs[strings.TrimSpace(name)]
		if !ok || n >= len(slots) {
			continue
		}
		*slots[n] = id
		n++
	}

	// The warrior's own debuffs are the rotation's job.
	debuffs := *core.FullDebuffs
	debuffs.ThunderClap = proto.TristateEffect_TristateEffectMissing
	debuffs.DemoralizingShout = proto.TristateEffect_TristateEffectMissing
	debuffs.DemoralizingRoar = proto.TristateEffect_TristateEffectMissing
	debuffs.CurseOfWeakness = proto.TristateEffect_TristateEffectMissing
	debuffs.FrostFever = proto.TristateEffect_TristateEffectMissing
	debuffs.Vindication = false
	debuffs.DemoralizingScreech = false
	debuffs.InfectedWounds = false
	debuffs.JudgementsOfTheJust = false
	debuffs.SunderArmor = false
	debuffs.ExposeArmor = false
	raidBuffs := *core.FullRaidBuffs
	raidBuffs.Bloodlust = false

	enemy := &proto.Target{
		Level:   83,
		MobType: proto.MobType_MobTypeGiant,
		Stats: stats.Stats{
			stats.Armor:       10643,
			stats.AttackPower: 805,
			stats.BlockValue:  76,
		}.ToFloatArray(),
		TankIndex:     0,
		SwingSpeed:    *swing,
		MinBaseDamage: *hit,
		ParryHaste:    true,
		DamageSpread:  0.3333,
		SpellSchool:   proto.SpellSchool_SpellSchoolPhysical,
	}

	for _, aplPath := range flag.Args() {
		player := &proto.Player{
			Race:      proto.Race_RaceHuman,
			Class:     proto.Class_ClassWarrior,
			Equipment: core.EquipmentSpecFromJsonString(string(mustRead(*gear))),
			Consumes: &proto.Consumes{
				BattleElixir:   proto.BattleElixir_ElixirOfExpertise,
				GuardianElixir: proto.GuardianElixir_ElixirOfProtection,
				Food:           proto.Food_FoodDragonfinFilet,
				DefaultPotion:  proto.Potions_IndestructiblePotion,
				PrepopPotion:   proto.Potions_IndestructiblePotion,
			},
			Buffs:         core.FullIndividualBuffs,
			TalentsString: *talents,
			Glyphs:        g,
			Profession1:   proto.Profession_Engineering,
			Profession2:   proto.Profession_Blacksmithing,
			Rotation:      core.APLRotationFromJsonString(string(mustRead(aplPath))),
			Spec: &proto.Player_ProtectionWarrior{ProtectionWarrior: &proto.ProtectionWarrior{
				Options: &proto.ProtectionWarrior_Options{
					Shout:        proto.WarriorShout_WarriorShoutCommanding,
					StartingRage: *rage,
				},
			}},
			InFrontOfTarget: true,
			ReactionTimeMs:  100,
		}
		raid := core.SinglePlayerRaidProto(player, core.FullPartyBuffs, &raidBuffs, &debuffs)
		raid.Tanks = []*proto.UnitReference{{Type: proto.UnitReference_Player, Index: 0}}
		encounterTargets := []*proto.Target{}
		for i := 0; i < *targets; i++ {
			encounterTargets = append(encounterTargets, enemy)
		}
		res := core.RunRaidSim(&proto.RaidSimRequest{
			Raid: raid,
			Encounter: &proto.Encounter{
				Duration:          *dur,
				DurationVariation: *variation,
				Targets:           encounterTargets,
			},
			SimOptions: &proto.SimOptions{Iterations: int32(*iters), RandomSeed: *seed},
		})
		if res.ErrorResult != "" {
			fmt.Fprintln(os.Stderr, aplPath, res.ErrorResult)
			os.Exit(1)
		}
		p := res.RaidMetrics.Parties[0].Players[0]
		casts := map[string]float64{}
		targetThreat := make([]float64, *targets)
		for _, a := range p.Actions {
			for _, tm := range a.Targets {
				if int(tm.UnitIndex) < len(targetThreat) {
					targetThreat[tm.UnitIndex] += tm.Threat
				}
			}
			if name, ok := names[a.Id.GetSpellId()]; ok {
				for _, t := range a.Targets {
					casts[name] += float64(t.Casts)
				}
			}
		}
		if *detail {
			// Every action: casts per fight and threat per second.
			for _, a := range p.Actions {
				c, th := int32(0), 0.0
				for _, t := range a.Targets {
					c += t.Casts
					th += t.Threat
				}
				if c > 0 || th > 0 {
					fmt.Printf("   %-40v %6.1f casts/fight %7.0f tps\n", a.Id, float64(c)/float64(*iters), th/float64(*iters)/res.AvgIterationDuration)
				}
			}
		}
		minutes := res.AvgIterationDuration / 60 * float64(*iters)
		keys := make([]string, 0, len(casts))
		for k := range casts {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		parts := []string{}
		for _, k := range keys {
			parts = append(parts, fmt.Sprintf("%s %.1f", k, casts[k]/minutes))
		}
		perTarget := ""
		if *targets > 1 {
			// Each enemy's share of the total threat (threat not aimed at one is spread evenly).
			sum := 0.0
			for _, v := range targetThreat {
				sum += v
			}
			lowest := math.Inf(1)
			for _, v := range targetThreat {
				lowest = math.Min(lowest, p.Threat.Avg*v/sum)
			}
			perTarget = fmt.Sprintf(" lowest %6.0f", lowest)
		}
		label := strings.TrimSuffix(aplPath[strings.LastIndex(aplPath, "/")+1:], ".apl.json")
		fmt.Printf("%-22s %7.1f tps +/- %4.1f%s | %6.1f dps | taken %6.0f/s, died %4.1f%% | per min: %s\n", label, p.Threat.Avg,
			p.Threat.Stdev/math.Sqrt(float64(*iters)), perTarget, p.Dps.Avg, p.Dtps.Avg, 100*p.ChanceOfDeath, strings.Join(parts, ", "))
	}
}

func mustRead(path string) []byte {
	data, err := os.ReadFile(path)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	return data
}
