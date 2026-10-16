# Releasing a playtest build

1. Bump the version: `config/version` in project.godot (it is written into every run log), then add `release_notes/vX.Y.Z.md`.
2. In Godot: Project > Export > Windows Desktop > Export Project (Embed PCK on) to a clean folder named
   `DrownedCourt-X.Y.Z`.
3. Optionally add `PLAYTEST.md` as `README.txt` to that folder. Ship the `.console.exe` too only if you want crash logs.
4. Zip it as `DrownedCourt-X.Y.Z-win.zip`.
5. GitHub > Releases > Create a new release. Tag `vX.Y.Z`, title "Playtest build X.Y.Z", paste the notes from
   `release_notes/vX.Y.Z.md`, attach the zip, publish.
6. Send friends the release link. For a private repo, invite them first (Settings > Collaborators).
