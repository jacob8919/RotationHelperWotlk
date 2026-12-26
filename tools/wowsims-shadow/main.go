// Runs Shadow Priest rotations (APL JSON files) head to head with the same
// gear, talents, glyphs, buffs and seed, and prints DPS, how much of each
// DoT's time was up, and casts per minute.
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
	"github.com/wowsims/wotlk/sim/priest/shadow"
)

var names = map[int32]string{
	48160: "vt", 48125: "swp", 48300: "dp", 48127: "mb", 48156: "mf", 53023: "sear", 48158: "swd",
	34433: "fiend", 47585: "disp", 14751: "focus",
}

func main() {
	gear := flag.String("gear", "p2", "gear set: preraid, p1, p2, p3, p4, or a gear set json")
	talents := flag.String("talents", "05032031--325023051223010323151301351", "talents (wowhead format)")
	glyphs := flag.String("glyphs", "shadow,mindflay,swp", "major glyphs: shadow, mindflay, swp, quickpain, dispersion, swd")
	targets := flag.Int("targets", 1, "number of targets")
	iters := flag.Int("iters", 3000, "iterations")
	dur := flag.Float64("dur", 180, "fight length, seconds")
	variation := flag.Float64("var", 15, "fight length +/- seconds")
	clip := flag.Int("clip", 100, "channel clip delay, ms (how late a cut Mind Flay's next cast starts)")
	lust := flag.Bool("lust", true, "Bloodlust at the pull")
	seed := flag.Int64("seed", 101, "random seed")
	flag.Parse()

	shadow.RegisterShadowPriest()
	if !strings.HasSuffix(*gear, ".json") {
		*gear = "ui/shadow_priest/gear_sets/" + *gear + ".gear.json"
	}

	g := &proto.Glyphs{
		Minor1: int32(proto.PriestMinorGlyph_GlyphOfFortitude),
		Minor2: int32(proto.PriestMinorGlyph_GlyphOfShadowProtection),
		Minor3: int32(proto.PriestMinorGlyph_GlyphOfShadowfiend),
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

	raidBuffs := *core.FullRaidBuffs
	raidBuffs.Bloodlust = *lust
	individual := *core.FullIndividualBuffs
	individual.VampiricTouch = true
	debuffs := *core.FullDebuffs

	for _, aplPath := range flag.Args() {
		player := &proto.Player{
			Race:      proto.Race_RaceUndead,
			Class:     proto.Class_ClassPriest,
			Equipment: core.EquipmentSpecFromJsonString(string(mustRead(*gear))),
			Consumes: &proto.Consumes{
				Flask:         proto.Flask_FlaskOfTheFrostWyrm,
				Food:          proto.Food_FoodFishFeast,
				DefaultPotion: proto.Potions_PotionOfSpeed,
				PrepopPotion:  proto.Potions_PotionOfWildMagic,
			},
			Buffs:         &individual,
			TalentsString: *talents,
			Glyphs:        g,
			Profession1:   proto.Profession_Engineering,
			Profession2:   proto.Profession_Tailoring,
			Rotation:      core.APLRotationFromJsonString(string(mustRead(aplPath))),
			Spec: &proto.Player_ShadowPriest{ShadowPriest: &proto.ShadowPriest{
				Options: &proto.ShadowPriest_Options{Armor: proto.ShadowPriest_Options_InnerFire},
			}},
			ChannelClipDelayMs:      int32(*clip),
			ReactionTimeMs:          100,
			DistanceFromTarget:      20,
			NibelungAverageCasts:    11,
			NibelungAverageCastsSet: true,
		}
		raid := core.SinglePlayerRaidProto(player, core.FullPartyBuffs, &raidBuffs, &debuffs)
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
			if name, ok := names[a.Id.GetSpellId()]; ok {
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

var majorGlyphs = map[string]int32{
	"shadow":     int32(proto.PriestMajorGlyph_GlyphOfShadow),
	"mindflay":   int32(proto.PriestMajorGlyph_GlyphOfMindFlay),
	"swp":        int32(proto.PriestMajorGlyph_GlyphOfShadowWordPain),
	"dispersion": int32(proto.PriestMajorGlyph_GlyphOfDispersion),
	"swd":        int32(proto.PriestMajorGlyph_GlyphOfShadowWordDeath),
	"quickpain":  quickPain,
}

func mustRead(path string) []byte {
	data, err := os.ReadFile(path)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	return data
}
