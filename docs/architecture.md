# Architecture

## Layers

| Layer | Holds | Rule |
| --- | --- | --- |
| `lib/features`, `lib/app` | Screens, navigation, theme, motion | No training rules, no Firestore calls |
| `lib/app/providers.dart` | Riverpod providers joining data and rules | Everything can be replaced in tests |
| `lib/data` | Firestore repositories, backup, notifications | Writes are fire-and-forget |
| `lib/domain` | Plain Dart models and formatting | No Flutter or Firebase widgets |
| `rust/` (`gym_core`) | Progression, records, recovery, streaks, badges, plates, backup checks | Pure functions: no I/O, no clock |

`flutter_rust_bridge` generates the Dart side of `rust/src/api`. After changing
it run `flutter_rust_bridge_codegen generate`.

## Saving a set

```mermaid
sequenceDiagram
  participant U as User
  participant S as Session screen
  participant C as gym_core
  participant R as SessionRepository
  participant F as Firestore cache
  U->>S: slides to save
  S->>C: checkRecord(best before today, this set)
  C-->>S: new record
  S->>R: logExercise(...)
  R->>F: batch write, not awaited
  F-->>S: snapshot with the new sets
  F-->>F: syncs when online
```

The future of a Firestore write only completes once the server has it. Awaiting
it would freeze the app in a basement gym, so no screen does.

## Data

```
users/{uid}                     name, seedVersion, settings
  program_days/{mon..sun, leg}  exercises and targets, `edited` once changed
  sessions/{YYYY-MM-DD}         one per day, so a closed app can resume
  sets/{id}                     one per set
  cardio/{id}
  body_weight/{YYYY-MM-DD}
  nutrition/{YYYY-MM-DD}        protein and water, changed by increments
```

The catalog (16 machines, 70 exercises, muscles per exercise) ships inside the
app. `tools/seed/build-seed.mjs` generates it from the tables in the
specification, so the two cannot drift apart.

A backup is one JSON file. Rust validates and migrates it before the app writes
anything, and an export is checked the same way before it is handed out.

## Illustrations that move

`tools/illustrations` describes each exercise as a scene: a figure with joints
and a machine with moving parts, as a function of the position in the rep.
`render.mjs` writes the still SVG. `animate.mjs` samples the same scene and
stores only the shapes that change, about 19 KB per exercise. `ExerciseMotion`
interpolates between the samples on a canvas, with a slower way down than up.

When the system asks for reduced motion the still picture is shown and
animations stop.

## Decisions worth knowing

- **Recovery is an estimate.** Each muscle recovers over a fixed time from the
  sets logged for it, helping muscles counting for less. The app says so.
- **A short week pauses a streak; only an empty week ends it.** The goal is to come
  back next week.
- **Records compare with days before today**, so three heavier sets in a row are
  celebrated once.
