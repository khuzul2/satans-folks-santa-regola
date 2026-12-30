# Rules for every writing agent

Read this, your task brief, and only the document sections your brief names.

## Before you start

- You work in your own git worktree. Run `git log --oneline -5` and `python tools/gd.py import` (once it exists) before anything else.
- Make a branch `task/<ID>-<slug>` if you are not already on one. Never commit to `main`, never push, never rebase or force anything.
- Folder ownership is in implementation-plan.md §2. Stay inside your role's folders plus the shared ones (`tests/unit/<role>/`, `tests/integration/<role>/`, `content_src/text/<role>.csv`, `content_src/assets/manifest/<role>.json`, your own `src/rules/<system>_rules.gd`). Need a change elsewhere? Say so in your report; do not make it.

## Code

- Godot 4.7, strictly typed GDScript (architecture.md §3): never `:=`, typed loop variables, no `int(variant)`, no `randf()` (use `Rng.stream(name)`), no magic balance numbers in code (they go in `content/rules/*.tres`), player-facing text through `tr()`.
- Never call `sin`, `sign` or another built-in a variable name. `trait` is reserved: say `mark`.
- In a fresh worktree run `git lfs pull` first (heightmaps, models and textures are LFS). Then copy the main checkout's import cache to skip a cold import of several minutes: `cp -r /c/dev/satans-folks-santa-regola/.godot ./` (Git Bash, from your worktree root; it is never committed), then `python tools/gd.py import`.
- **Keep the disk clean** (the human, 2026-12-30). A worktree with its import cache takes over a gigabyte and an exported test version about 4 GB. Delete an exported version as soon as its measurement is reported: `python tools/disk_care.py measured <folder>`. One that still waits to be measured stays. Delete frame sequences once the clip or sheet is made. Never send a command's endless output to a log.
- Run Godot only through `python tools/gd.py`. Never trust an exit code alone. Godot executable: `%USERPROFILE%\bin\godot47\Godot_v4.7-stable_win64_console.exe`. Blender: `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`.
- Every script referenced by another has a `class_name`; file name is its snake_case. Commit `.uid` and `.import` files, never `.godot/`.
- No `TODO` without a task ID.

## Proof

- Add or extend tests; run `python tools/gd.py check` and quote the `[TEST] done` line.
- **Cloud first** (the human, 2026-12-25): keep their PC free for modelling, rigging and rendering. Push the commit to your own `claude/...` branch: the workflow `check` (`.github/workflows/check.yml`) runs the whole check and the fights on GitHub's Windows machines, in about 10 minutes. Green means the job `result` is green. On the PC only what needs its graphics card, Blender, or a quick look at one test.
- **Anything new that can be seen is of film quality from its first version** (the human, 2026-12-29): art-direction.md §1.1, connected as in architecture.md §13.3. No stand-ins in the game's world, no "better version later". Say in your report which rows of both tables it meets.
- Anything visible: make captures with `tools/capture/` and **open the PNGs and look at them**. Describe what is wrong before what is right.
- **The human uses this computer while you work.** Never open a visible game window: tests and builders run headless; `gd.py capture` renders in an off-screen, unfocusable window by default; bots and the playtest harness run with `gd.py play --background`. Only `gd.py play` without `--background` (a window for the human) may show. Rendering cannot run with `--headless` (no GPU renderer), so captures still use the GPU.
- Never claim something works without running it.

## Safety

- The repository is **public**. Never write personal data, user names, e-mail addresses, local user paths, keys or tokens into a committed file. Use `%USERPROFILE%` or environment variables, never `C:\Users\<name>`.
- No asset without a manifest entry with source and licence (architecture.md §13.1). Only CC0, public domain, or the two OFL fonts.
- Never spend Tripo credits, create accounts or sign in. Billed steps are the director's.
- The same failure three times: stop and report the smallest failing case. Never weaken or delete a test.

## Report (at most 25 lines)

What changed (files), evidence (test names and the `[TEST] done` line, image paths, numbers), what is not done, risks, and the branch name with its last commit hash. Commit everything on your branch before you report.
