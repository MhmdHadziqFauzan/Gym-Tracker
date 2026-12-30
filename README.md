# Gym Tracker

[![CI](https://github.com/MhmdHadziqFauzan/Gym-Tracker/actions/workflows/ci.yml/badge.svg)](https://github.com/MhmdHadziqFauzan/Gym-Tracker/actions/workflows/ci.yml)

An Android app that runs my gym training: it says what to train today, which
weight to put on, and shows whether I am getting stronger. It works fully
offline at the gym and syncs later.

**Flutter** for the UI, **Rust** for every training rule, **Firebase** for
sign-in and sync.

| Today | Workout | New record | Rest |
| --- | --- | --- | --- |
| ![Today screen](docs/screenshots/today.png) | ![Logging an exercise](docs/screenshots/stage.png) | ![Record celebration](docs/screenshots/record.png) | ![Full-screen rest timer](docs/screenshots/rest.png) |

| Recap | Progress | Exercise | Body weight |
| --- | --- | --- | --- |
| ![Workout recap](docs/screenshots/summary.png) | ![Recovery map and streak](docs/screenshots/progress.png) | ![Exercise detail](docs/screenshots/exercise.png) | ![Weight trend](docs/screenshots/weight.png) |

<sub>Screenshots use generated demo data.</sub>

## What it does

- **Suggests the day** (Push, Pull, Leg, Full Body) from the last workouts and
  shows how rested the muscles of each day are.
- **Logs a set in seconds**: weights and reps are filled in from last time with
  the next step already worked out, then one slide saves the exercise.
- **Moving illustrations** for all 71 exercises, drawn by a generator in this
  repository. No videos and no downloads.
- **Workout time** one tap away in every session, with a pause page for prayer and
  breaks.
- **Rest timer** that opens full screen, counts down in the status bar (a Live
  Update on Android 16+) and pops up over other apps when the rest is over, plus
  warm-up sets and the plates for each side.
- **Rest days** lock the workout card behind a padlock until you change your mind.
- **Records** are celebrated the moment they happen; the recap compares the
  workout with the last one and makes a picture to share.
- **Progress**: weekly streak with growing goals, recovery body map, volume,
  training days, badges and progressive overload per machine.
- **Body weight, protein and water** with a tap.
- **Updates itself**: a popup offers new releases, checks the download and hands
  it to the Android installer.
- **Yours to change**: edit the program, dumbbells, plates, goals and reminders.
  Export and import everything as one JSON file.

## How it is built

```mermaid
flowchart LR
  UI["Flutter UI<br/>lib/features"] --> P["Riverpod providers<br/>lib/app/providers.dart"]
  P --> R["Repositories<br/>lib/data"]
  P --> C["gym_core (Rust)<br/>pure functions"]
  R <--> F[("Firestore<br/>+ offline cache")]
  G["Node generators<br/>tools/"] --> A["Assets<br/>catalog, SVG, motion"]
  A --> UI
```

- Rust has no I/O and no clock. Dates go in as arguments, so every rule is a
  plain unit test.
- The UI never waits for a write. Firestore's local cache answers at once and
  syncs when there is a connection.
- Security rules keep each user inside `users/{uid}`; they are tested against
  the Firestore emulator.

More in [docs/architecture.md](docs/architecture.md). The full specification is
[gym-tracker-spec.md](gym-tracker-spec.md) (Indonesian).

## Download

[![Download APK](docs/download-button.svg)](https://github.com/MhmdHadziqFauzan/Gym-Tracker/releases/latest/download/gym-tracker.apk)

Android 7.0 or newer. Open the file on your phone and allow installs from that
source. All versions are on the
[releases page](https://github.com/MhmdHadziqFauzan/Gym-Tracker/releases).

## Run it

You need Flutter 3.50, Rust (stable) and the Android SDK with an NDK.

```sh
flutter pub get
flutter run
```

Debug builds also offer a sign-in with just a username. Google sign-in needs
the SHA-1 of your signing key in your own Firebase project: run
`flutterfire configure`, then `firebase deploy --only firestore`.

### Release build

`flutter build apk --release` signs with the key described in
`android/key.properties` (`storeFile`, `storePassword`, `keyAlias`,
`keyPassword`; not in git). Without that file it uses the debug key.

### Publishing an update

1. Raise `version` in `pubspec.yaml` (both the name and the build number).
2. Build with the release key (`flutter build apk --release --target-platform
   android-arm64`) and rename the file to `gym-tracker.apk`. Release builds are
   for 64-bit ARM phones only, which keeps the download small.
3. Make the small update file for people on the version before, a few MB instead
   of the whole app (used by the app from 1.1.2 on):
   `cd rust && cargo run --release --example make_patch -- old.apk new.apk update-from-1.1.2.patch`
4. Publish a GitHub Release with the tag `vX.Y.Z` and both files. The download
   button and the popup in the app pick them up. Without a fitting patch the app
   downloads the whole APK.

## Tests

```sh
cd rust && cargo test && cargo build && cd ..  # rules; builds the library the Dart tests load
flutter test                                   # widgets, every screen, large text
cd tools/firestore-rules && npm ci && npm test # security rules (Firebase CLI, Java 25)
```

The integration test signs in, logs an exercise and reads it back on a device,
against local Firebase emulators. **It uninstalls the app afterwards**, so use a
spare emulator:

```sh
firebase emulators:start --only auth,firestore --project demo-gym-tracker
flutter test integration_test/app_test.dart --dart-define=FIREBASE_EMULATOR=10.0.2.2
```

Refresh the screenshots with
`SCREENSHOTS=docs/screenshots flutter test test/app_screens_test.dart`.

## Credits

[Archivo](https://github.com/Omnibus-Type/Archivo) by Omnibus-Type, SIL Open
Font License. The recovery map is an estimate from logged sets, not medical
advice.
