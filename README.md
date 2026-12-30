# Headroom

A lift tracker for iPhone (iOS 18 or later) that plans training for muscle size around a weekly recovery limit for each muscle. Open `Headroom.xcodeproj` in Xcode and run it. To run it on an iPhone, put your Apple team ID in `Signing.local.xcconfig` (see `Signing.xcconfig`).

- `HeadroomKit`: the training engine, with no interface code. `./test.sh` runs its tests, with or without Xcode.
- `Headroom`: the SwiftUI app. Data is one JSON file on the phone.
- `HeadroomWidget`: the Home Screen widget. The app leaves it a small copy of the weekly sets in a shared folder (an App Group), and the training log itself stays in the app. If you use your own team, change `com.thomas0x2.headroom` in the project, `Headroom.entitlements` and `SharedVolume.swift`.
- `whoop-server`: optional WHOOP sign-in. See `docs/whoop.md`.
- `tools/snapshot.sh <folder>`: saves a picture of each screen without the simulator.

## Exercises and plans

The library has 71 exercises, listed in `Library.swift` with the muscles, equipment and rep range of each. Lifters can keep several plans, build their own, or get one suggested for their days and equipment. Weekly set targets and limits belong to the lifter's muscles, not to a plan, so they carry over when the plan or an exercise changes.

To add technique for an exercise, put these files in `Headroom/Technique`, named after its ID in `Library.swift`. No code changes are needed, and the tests check the files.

- `bench-side.mp4` and `bench-front.mp4`: one repetition that loops, 4:3, without sound. One view is enough.
- `bench.json`: steps, common mistakes and sources, and cues with the second at which each one shows.

## How the plan works

- **Weight**: each exercise has a rep range. The weight stays until every set reaches the top of the range, then goes up one step. It comes down when at least half of the sets miss the bottom of the range two workouts in a row.
- **Limit**: each session shows whether a muscle recovered from its past seven days of sets, using strength against the recent best and reported soreness. A Bayesian estimate starts at a typical value and moves with that evidence. The plan's ceiling stays 2.5 sets or more under the estimate.
- **Sets**: start at about 60% of the ceiling. Add one only when strength has stalled for two weeks and recovery is good. Take two away when recovery is poor two sessions in a row.
- **Rest**: 90 seconds for single-joint lifts, 2 minutes for other upper-body lifts and 3 for big leg lifts, plus 30 seconds after an all-out set. You can pick another time for any exercise.
- **Effort**: sets aim for 2 reps left, and the last set of machine, cable and safe single-joint exercises for 0 to 1. Easy weeks, sore muscles and low energy turn that off.
- **Effort tests**: now and then the last set of one safe single-joint exercise goes to failure, and the lifter says at which rep it felt like 2 were left. The app asks for more or fewer reps left when their tests show they misjudge it. Heavy barbell lifts never move closer to failure because of this.
- **Easy week**: only when at least half of the muscles, and three or more, have had two bad sessions in a row. There is no fixed schedule.
- **Bad days**: one bad session only holds the weight and sets. It can't lower a limit or start an easy week until the next session is bad too.

## Records and progress

- **Records**: a set is a record when it is heavier than anything before it on that exercise, or has more reps than any set at that weight or more. Each exercise gets at most one per workout, and the first workout sets the baseline. Records are worked out from the log, so deleting a workout corrects them.
- **Strength by muscle**: the average change in estimated one-rep max on the exercises that train the muscle directly. Each exercise is compared only with itself, and easy weeks are left out.
- **Widget**: total hard sets in each week, each set counted once. The large size adds this week's sets and limit for each muscle, where exercises that only assist count half. Weeks start on the same day as the plan's.
- **Weekly sets**: hard sets for a muscle in each week of the plan, next to its current limit.

The typical values, thresholds and 2.5-set margin are judgement calls. They are constants in `Recovery.swift` and `Planner.swift`. The simulated lifters in the tests check that the plan behaves, not that it matches real people. A limit can only be learned from volumes the lifter has tried.
