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