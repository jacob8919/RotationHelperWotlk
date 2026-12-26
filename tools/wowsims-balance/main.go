// Runs Balance Druid rotations (APL JSON files) head to head with the same
// gear, talents, glyphs, buffs and seed, and prints DPS, time out of mana
// and casts per minute.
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
	"github.com/wowsims/wotlk/sim/druid/balance"
)

var names = map[int32]string{
	48461: "wrath", 48465: "starfire", 48463: "mf", 48468: "is", 53201: "starfall", 65861: "treants",
	48467: "hurricane", 61384: "typhoon", 770: "ff",
}

var itemNames = map[int32]string{40211: "speedpot", 40212: "wildmagicpot"}

// WoWSims' presets for each phase: gear set, talents, major glyphs.
var phases = map[string][3]string{
	"p1": {"p1", "5032003115331303213305311231--205003012", "focus,insectswarm,starfall"},
	"p2": {"p2", "5012203115331303213305311231--205003012", "starfire,insectswarm,starfall"},
	"p3": {"p3_horde", "5102223115331303213305311031--205003012", "starfire,moonfire,starfall"},
	"p4": {"p4_horde", "5102223115331303213305311031--205003012", "focus,insectswarm,starfall"},
}

var majorGlyphs = map[string]int32{
	"focus":       int32(proto.DruidMajorGlyph_GlyphOfFocus),
	"starfire":    int32(proto.DruidMajorGlyph_GlyphOfStarfire),
	"insectswarm": int32(proto.DruidMajorGlyph_GlyphOfInsectSwarm),
	"moonfire":    int32(proto.DruidMajorGlyph_GlyphOfMoonfire),
	"starfall":    int32(proto.DruidMajorGlyph_GlyphOfStarfall),
	"hurricane":   int32(proto.DruidMajorGlyph_GlyphOfHurricane),
	"monsoon":     int32(proto.DruidMajorGlyph_GlyphOfMonsoon),
}

func main() {
	gear := flag.String("gear", "p2", "p1, p2, p3 or p4 (WoWSims' gear set, talents and glyphs of that phase), or a gear set json")
	talents := flag.String("talents", "", "talents (wowhead format); default: the phase's")
	glyphs := flag.String("glyphs", "", "major glyphs: focus, starfire, insectswarm, moonfire, starfall, hurricane, monsoon; default: the phase's")
	targets := flag.Int("targets", 1, "number of targets")
	iters := flag.Int("iters", 3000, "iterations")
	dur := flag.Float64("dur", 180, "fight length, seconds")
	variation := flag.Float64("var", 15, "fight length +/- seconds")
	lust := flag.Bool("lust", true, "Bloodlust in the fight (the rotation says when)")
	prepot := flag.Bool("prepot", true, "a Potion of Wild Magic just before the pull (the one in the fight then waits a minute)")
	potionName := flag.String("potion", "speed", "the potion used in the fight: speed or wildmagic")
	seed := flag.Int64("seed", 101, "random seed")
	flag.Parse()

	balance.RegisterBalanceDruid()
	phase, ok := phases[*gear]
	if !ok {
		phase = phases["p2"]
		phase[0] = ""
	}
	if phase[0] != "" {
		*gear = "ui/balance_druid/gear_sets/" + phase[0] + ".gear.json"
	}
	if *talents == "" {
		*talents = phase[1]
	}
	if *glyphs == "" {
		*glyphs = phase[2]
	}

	g := &proto.Glyphs{
		Minor1: int32(proto.DruidMinorGlyph_GlyphOfTyphoon),
		Minor2: int32(proto.DruidMinorGlyph_GlyphOfUnburdenedRebirth),
		Minor3: int32(proto.DruidMinorGlyph_GlyphOfTheWild),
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

	// WoWSims' Balance defaults.
	raidBuffs := proto.RaidBuffs{
		ArcaneBrilliance: true, Bloodlust: *lust, DivineSpirit: true,
		GiftOfTheWild: proto.TristateEffect_TristateEffectImproved, IcyTalons: true,
		MoonkinAura: proto.TristateEffect_TristateEffectImproved, LeaderOfThePack: proto.TristateEffect_TristateEffectImproved,
		PowerWordFortitude: proto.TristateEffect_TristateEffectImproved, SanctifiedRetribution: true,
		StrengthOfEarthTotem: proto.TristateEffect_TristateEffectImproved, TrueshotAura: true, WrathOfAirTotem: true,
		DemonicPactSp: 500,
	}
	individual := proto.IndividualBuffs{
		BlessingOfKings: true, BlessingOfMight: proto.TristateEffect_TristateEffectImproved,
		BlessingOfWisdom: proto.TristateEffect_TristateEffectImproved, VampiricTouch: true,
	}
	party := proto.PartyBuffs{HeroicPresence: true}
	debuffs := proto.Debuffs{
		BloodFrenzy: true, EbonPlaguebringer: true, FaerieFire: proto.TristateEffect_TristateEffectImproved,
		HeartOfTheCrusader: true, JudgementOfWisdom: true, ShadowMastery: true, SunderArmor: true, TotemOfWrath: true,
	}

	prepop := proto.Potions_PotionOfWildMagic
	if !*prepot {
		prepop = proto.Potions_UnknownPotion
	}
	potion := proto.Potions_PotionOfSpeed
	if *potionName == "wildmagic" {
		potion = proto.Potions_PotionOfWildMagic
	}
	for _, aplPath := range flag.Args() {
		player := &proto.Player{
			Race:      proto.Race_RaceTauren,
			Class:     proto.Class_ClassDruid,
			Equipment: core.EquipmentSpecFromJsonString(string(mustRead(*gear))),
			Consumes: &proto.Consumes{
				Flask:         proto.Flask_FlaskOfTheFrostWyrm,
				Food:          proto.Food_FoodFishFeast,
				DefaultPotion: potion,
				PrepopPotion:  prepop,
			},
			Buffs:         &individual,
			TalentsString: *talents,
			Glyphs:        g,
			Profession1:   proto.Profession_Engineering,
			Profession2:   proto.Profession_Tailoring,
			Rotation:      core.APLRotationFromJsonString(string(mustRead(aplPath))),
			Spec: &proto.Player_BalanceDruid{BalanceDruid: &proto.BalanceDruid{
				Options: &proto.BalanceDruid_Options{InnervateTarget: &proto.UnitReference{}},
			}},
			ReactionTimeMs:          100,
			DistanceFromTarget:      18,
			NibelungAverageCasts:    11,
			NibelungAverageCastsSet: true,
		}
		raid := core.SinglePlayerRaidProto(player, &party, &raidBuffs, &debuffs)
		encounterTargets := []*proto.Target{}
		for i := 0; i < *targets; i++ {
			encounterTargets = append(encounterTargets, core.NewDefaultTarget())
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
		for _, a := range p.Actions {
			name, ok := names[a.Id.GetSpellId()]
			if !ok {
				name, ok = itemNames[a.Id.GetItemId()]
			}
			if ok {
				for _, t := range a.Targets {
					casts[name] += float64(t.Casts)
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
		label := strings.TrimSuffix(aplPath[strings.LastIndex(aplPath, "/")+1:], ".apl.json")
		fmt.Printf("%-22s %8.1f dps  +/- %4.1f | oom %4.1f%% | per min: %s\n", label, p.Dps.Avg,
			p.Dps.Stdev/math.Sqrt(float64(*iters)), 100*p.SecondsOomAvg/res.AvgIterationDuration, strings.Join(parts, ", "))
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
