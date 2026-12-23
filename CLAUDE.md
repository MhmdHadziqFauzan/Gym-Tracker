# Gym Tracker

Personal gym-logging Android app (Flutter + Firebase + Rust core), also a portfolio project. Discussion with the owner is in Indonesian.

## Read first, every session

1. `_Source.Data/Memory/README.md` and the files it lists: context, decision log, illustration system, UI flow, progress and next steps.
2. `gym-tracker-spec.md`: full technical spec (build by milestone, ask before moving to the next one).

## Keep the memory up to date

Record every new decision or discussion with the owner in `_Source.Data/Memory/` in the same session (decisions → `02-decisions.md`, status → `05-progress.md`), with absolute dates. If it changes the spec, update `gym-tracker-spec.md` too.

## Layout

- `_Source.Data/`: source catalog (`katalog_alat_gym.docx`), original equipment photos (`foto_alat/`), and `Memory/`.
- `tools/illustrations/`: Node generator for the equipment and exercise illustrations. `node render.mjs [code ...]` (rounded style).
- `design/illustrations/`: generated SVGs and PNG previews.
