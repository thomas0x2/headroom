# Headroom

A lift tracker for iPhone (iOS 18 or later) that plans training for muscle size around a weekly recovery limit for each muscle. Open `Headroom.xcodeproj` in Xcode and run it. To run it on an iPhone, put your Apple team ID in `Signing.local.xcconfig` (see `Signing.xcconfig`).

- `HeadroomKit`: the training engine, with no interface code. `./test.sh` runs its tests, with or without Xcode.
- `Headroom`: the SwiftUI app. Data is one JSON file on the phone.
- `whoop-server`: optional WHOOP sign-in. See `docs/whoop.md`.
- `tools/snapshot.sh <folder>`: saves a picture of each screen without the simulator.

## Exercises and plans

The library has 71 exercises, listed in `Library.swift` with the muscles, equipment and rep range of each. Lifters can keep several plans, build their own, or get one suggested for their days and equipment. Weekly set targets and limits belong to the lifter's muscles, not to a plan, so they carry over when the plan or an exercise changes.

To add technique for an exercise, put these files in `Headroom/Technique`, named after its ID in `Library.swift`. No code changes are needed, and the tests check the files.

- `bench-side.mp4` and `bench-front.mp4`: one repetition that loops, 4:3, without sound. One view is enough.
- `bench.json`: steps, common mistakes and sources, and cues with the second at which each one shows.

## How the plan works

- **Weight**: reps go up until every set reaches the top of the range, then weight goes up one step. Missing the bottom of the range lowers it.
- **Limit**: each session shows whether a muscle recovered from its past seven days of sets, using strength against the recent best and reported soreness. A Bayesian estimate starts at a typical value and moves with that evidence. The plan's ceiling stays 2.5 sets or more under the estimate.
- **Sets**: start at about 60% of the ceiling. Add one only when strength has stalled for two weeks and recovery is good. Take two away when recovery is poor.
- **Rest**: 90 seconds for single-joint lifts, 2 minutes for other upper-body lifts and 3 for big leg lifts, plus 30 seconds after an all-out set. You can pick another time for any exercise.
- **Easy week**: after eight weeks, or when at least half of the muscles aren't recovering.

The typical values, thresholds and 2.5-set margin are judgement calls. They are constants in `Recovery.swift` and `Planner.swift`. The simulated lifters in the tests check that the plan behaves, not that it matches real people. A limit can only be learned from volumes the lifter has tried.
