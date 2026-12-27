# TODO IMPROVEMENTS

> Last updated: 2026-09-12

## Pending Changes

### GUI freezes while applying a batch of tweaks
- **Category:** Bug / UI-UX
- **Source:** Read-through of `Start-WinMuteGui.ps1` `Invoke-Tweaks` and the button click handlers.
- **What:** `Apply`/`Undo` run synchronously on the WPF UI thread. Applying a large batch (say `-All`, 70 tweaks, several of them service/scheduled-task operations that block for a moment each) freezes the window. Windows will likely show "Not Responding" during that stretch, even though the process is fine.
- **Where:** `Start-WinMuteGui.ps1`, the `Invoke-Tweaks` function (~line 285) and its two callers (`BtnHeroApply.Add_Click`, `BtnApply.Add_Click`).
- **Why:** A frozen window during a real operation reads as a crash to a non-technical user, exactly who this GUI is for.
- **Risk:** Needs a judgment call on approach (`Dispatcher.Invoke` with a background runspace vs. a `BackgroundWorker` vs. simple `$window.Dispatcher.DoEvents()`-style pumping between tweaks). Also needs the Apply/Undo buttons disabled for the duration to prevent a double-click re-entering `Invoke-Tweaks` mid-run.
- **Effort:** Medium.
