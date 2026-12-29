# QA Log

## Loop 1

Version: 9 (data version 9, build tag v4c)

### Found (worst first)
- HIGH: Offline reward added cash but not lifetime earned (leaderboard/stage could lag). Fixed.
- MEDIUM: 67 per-pass detection used `>=` progress, which could award a pass when cars were only tied; changed to strict `>`.
- MEDIUM: Roblox Studio Play could not be driven by automation; most flows not visually tested.
- LOW: check_v8.py still referenced old version 8; updated to 9.
- LOW: Remote `count` handling relies on `tonumber`; non-numeric input becomes 1. Acceptable.

### Changed
- `v6/new/server.luau`: offline reward now updates `state.lifeEarned` and `data.lifeEarned`; 67 pass condition strict.
- `v6/new/shared.luau`: VERSION 9.
- `v8/build_v8.py`: build tag v4c.
- `v8/check_v8.py`: expected version 9.

### Tested
- SIMULATED: economy pacing Python check (starter car ~1.8 min to 150 cash, ~99 laps/30 min, ~$2,486/30 min).
- CODE REVIEW: claim lot, buy car, race/laps, upgrade, sell, recall, rebirth, daily, quests, shop, settings, save/rejoin, offline earnings, remote validation, 67 per-pass, sky leaderboard, drivers, monetization.
- NEEDS STUDIO: phone/tablet/PC layout, garages/track clipping, sounds, 6-player/full-garage lag, tutorial clarity, visual effects.

### Could not test
- Roblox Studio gameplay and UI; DataStore access in Studio; Robux purchase flows (placeholder IDs 0).

## Loop 2

Version: 10 (data version 10, build tag v4c)

### Harness
- Location: `qa/` folder. Run with `node qa/run_test.js`.
- Uses fengari to load the real `v6/new/shared.luau` and `v6/new/server.luau` with a Roblox shim (`qa/shim.lua`). Transforms `local states`/`startPlayer`/`hasValidGarage`/`performRebirth` to globals for test access. `qa/test_flow.lua` exercises flows and remote abuse.

### Findings
- CRITICAL: none new. Remote handlers validate strings, clamp counts, check ownership/cash, and ignore client roll results.
- HIGH: paid random odds are shown in the shop (`TurboOdds`), with chances read from config: Basic 60%, Rare 25%, Epic 10%, Legendary 4%, Mythic 0.8%, Super Ultra 0.05%, Secret 1%.
- MEDIUM: rebirth performed immediately on eligible purchase; if not eligible, receipt stays pending until eligible. Acceptable.
- LOW: odds sum to 1.0085 (slightly over 1) due to independent secret chance; rollTier still maps [0,1).

### Changed
- No game logic changes this loop beyond version bump; harness added.

### Tested
- SIMULATED (harness): new player cash 1000, spin creates car, cash drops to 850, upgrade/sell/settings succeed, nil/huge/negative inputs do not crash, unknown car ignored, rebirth spam handled.
- CODE REVIEW: remote list includes ActionRequest only; handlers for spin, upgrade, sell, buy_slot, rebirth, claim, recall, set_sfx_volume, shop_policy, prompt_pass, prompt_product all server-validated.
- Re-checked loop 1 fixes: offline reward updates lifeEarned (code path), 67 pass strict `>` (code path).
- NEEDS STUDIO: visual UI, multi-player lag, DataStore, Robux flows.