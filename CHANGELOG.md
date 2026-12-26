# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Fixed
- `AI07` now turns off the generative AI in Paint. It wrote to a key Windows does not read, so it had no effect. Apply it again to get the change.
- `PRIV03` is no longer in the recommended set. It turns OneDrive off completely, file sync included, and the text now says so.
- Undoing `SVC05` leaves Remote Registry disabled, the Windows default, instead of allowing it to start.
- Undoing `TEL01` removes the policy instead of leaving one behind.
- The GUI counts only the tweaks that were really applied.
- Portuguese text in the GUI has its accents.

## [1.0.1] - 2026-12-21

### Fixed
- Undo works again when more than one tweak was applied. The log was read as a single entry, so nothing was reverted and the log was deleted. Logs written by earlier versions are read correctly.
- Undo keeps the tweaks it could not revert, or that a `-Categories` filter left out, in the log instead of dropping them.
