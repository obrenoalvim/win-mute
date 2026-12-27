# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- The GUI's Customize list has a search box. It filters tweaks by name, description or category, ignoring case and accents. Esc clears it.
- The CLI has `-WhatIf`. It lists what would be applied, or reverted with `-Undo`, and changes nothing.
- The CLI warns about `-Ids` that do not exist or do not apply to this Windows version.

### Fixed
- `-Ids AI01,TEL02` works with `powershell -File`, where the list arrives as a single text and matched nothing.
- `AI07` now turns off the generative AI in Paint. It wrote to a key Windows does not read, so it had no effect. Apply it again to get the change.
- `PRIV03` is no longer in the recommended set. It turns OneDrive off completely, file sync included, and the text now says so.
- Undoing `SVC05` leaves Remote Registry disabled, the Windows default, instead of allowing it to start.
- Undoing `TEL01` removes the policy instead of leaving one behind.
- The GUI counts only the tweaks that were really applied.
- Portuguese text in the GUI has its accents.
- Removing apps works when the CLI is run from an open terminal. Every `APP` tweak failed with "The term 'Remove-Bloat' is not recognized".
- A service, task or app change that Windows refuses is now reported instead of counted as applied. The other steps of the tweak still run, the tweak stays in the log so Undo can revert it, and the CLI lists what failed.

## [1.0.1] - 2026-12-21

### Fixed
- Undo works again when more than one tweak was applied. The log was read as a single entry, so nothing was reverted and the log was deleted. Logs written by earlier versions are read correctly.
- Undo keeps the tweaks it could not revert, or that a `-Categories` filter left out, in the log instead of dropping them.
