# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [1.0.1] - 2026-12-21

### Fixed
- Undo works again when more than one tweak was applied. The log was read as a single entry, so nothing was reverted and the log was deleted. Logs written by earlier versions are read correctly.
- Undo keeps the tweaks it could not revert, or that a `-Categories` filter left out, in the log instead of dropping them.
