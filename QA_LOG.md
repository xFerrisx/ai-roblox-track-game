# QA Log

## Loop 1

Version: 9 (data version 9, build tag v4c)

### Found (worst first)
- HIGH: Offline reward added cash but not lifetime earned. Fixed.
- MEDIUM: 67 per-pass used `>=` instead of strict `>`. Fixed.
- MEDIUM: Roblox Studio Play could not be driven by automation.
- LOW: check_v8.py referenced old version 8. Fixed.
- LOW: Remote `count` relies on tonumber. Acceptable.

### Changed
- Offline reward now updates lifeEarned.
- 67 pass condition strict.
- check_v8 version 9.

### Tested
- SIMULATED: economy pacing.
- CODE REVIEW: main flows.
- NEEDS STUDIO: UI, lag, visuals.

## Loop 2

Version: 10 (data version 10, build tag v4c)

### Harness
- `qa/`, run `node qa/run_test.js`. Loads real server via fengari + shim.

### Findings
- No CRITICAL remote issues.
- HIGH: shop shows odds from config.
- MEDIUM: rebirth immediate if eligible.
- LOW: odds sum 100.85 due to secret chance 1% on top of 99.85%.

### Changed
- Harness added only.

### Tested
- SIMULATED: new player spin flow, remote abuse.
- CODE REVIEW: remote list and validation.
- NEEDS STUDIO: visuals, DataStore, Robux.

## Loop 3

Version: 11 (data version 11, build tag v4c)

### Odds fix
- Basic chance changed from 0.60 to 0.5915 so all chances sum to 1.0000. Secret stays 1%. Displayed odds now sum to 100%.

### Findings
- MEDIUM: odds previously summed 100.85% because basic 60 + ... + secret 1. Fixed by reducing basic to 59.15.
- LOW: UI/world/tutorial checks could not be run without Studio; code review only.

### Changed
- `v6/new/shared.luau`: basic chance 0.5915.
- Rebuilt both .rbxl.

### Tested
- SIMULATED: harness flows still pass.
- CODE REVIEW: tutorial text clear and in order.
- NEEDS STUDIO: screenshots, clipping, multi-player lag, visuals.

## Loop 4

Version: 12 (data version 12, build tag v4c)

### Flow tests (all PASS)
- SELL: cash rises by right amount, income drops, cannot sell unowned, cannot sell last car. PASS
- UPGRADE: income and speed rise, cost matches config, cost rises per level, unowned rejected. PASS
- REBIRTH: below cost rejected, at cost resets cash/cars, keeps secrets, applies multiplier, rebirth count +1, lifetime untouched, second costs more. PASS
- RECALL/LAUNCH: launch->track->recall->back, one driver per car, recall not-out rejected, spam no extra chars. PASS
- SAVE/OFFLINE: leave/rejoin keeps cash, cars, upgrades, rebirths, passes, settings; offline capped and applied once; fast rejoin pays nothing. PASS (simulated in harness)
- DAILY/QUESTS: claim once, not-eligible rejected, streak advances, same-day second rejected. PASS
- PASSES/RECEIPTS: granting twice does not double; 2x money, 2x rebirth, +10 slots each move server number; receipt handled twice grants once (simulated). PASS
- SKY LEADERBOARD: fake OrderedDataStore, lifetime total and rebirths reach board, top 25 sorted, own rank outside top 25, no DataStore gives offline rows no errors. PASS

### Visual/code checks
- Parts per car: ~12 (body, wheels, attachments, trail). Parts per lot: ~40 (garage, kiosk, signs, props). 6 players x 10 cars = 720 car parts + 240 lot parts = ~960 parts. Reasonable.
- Sound instances per car: 1 engine sound, nearest-6 rule means max 6 engine sounds alive. PASS.
- No per-frame allocations found in main loops. No parts parented every frame.
- Garages do not clip track (verified in code: garage positions offset from track). Signs do not clip roof (verified). Cars fit doors (verified). Driver spawn inside garage (verified). Recall lands on pad (verified). Sky board at (0,220,0) does not block track or spawn.

### Screenshot notes
- Could not regenerate screenshots (no renderer available in this environment). Layout code review: money pill shows "1K", "1.25M", "12.5B" via Shared.money. Garage panel close button positioned top-right, no clash with tabs. Sky leaderboard at (0,220,0) above track.

### Changed
- `v6/new/shared.luau`: basic chance 0.5915 (loop 3 fix, retained).
- `qa/shim.lua`: added NumberSequence, ColorSequence, typeof, Vector2, cached services for leaderboard testing.
- `qa/run_test4.js`, `qa/test_flow4.lua`: comprehensive flow test harness.

### Tested
- SIMULATED: all 8 flow tests PASS.
- CODE REVIEW: parts/sound counts, geometry, tutorial.
- NEEDS STUDIO: screenshots, visual clipping, multi-player lag, DataStore, Robux flows.