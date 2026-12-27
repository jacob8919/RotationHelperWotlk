// Only built on the upstream WoWSims checkout, where setup.sh applies
// whitemane-threat.patch: the switch for Whitemane Frostmourne's bear threat changes.
package main

import "github.com/wowsims/wotlk/sim/druid"

func init() {
	setWhitemaneThreat = func(on bool) { druid.WhitemaneThreat = on }
}
