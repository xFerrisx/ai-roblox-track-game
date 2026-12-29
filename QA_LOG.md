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