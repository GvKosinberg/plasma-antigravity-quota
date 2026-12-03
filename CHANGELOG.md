# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-03

### Added
- Native KDE Plasma 6 plasmoid (`io.github.gvkosinberg.agyquota`) with GPU-antialiased vector progress rings and progress bars.
- Gemini sparkle provider badge in both panel compact view and popup header (configurable).
- Full-width 2-column circular gauge summary card for Gemini 5-hour and weekly pools plus per-group progress bars, live local reset countdowns, Claude/GPT (3P) pool view, and AI Credits display.
- Official `agy` CLI collector (`contents/scripts/agy-quota-collect.py`) querying `agy -p "/usage" --output-format json` and `/credits` (0 tokens, atomic `0600` cache, offline stale preservation, `fcntl.flock` concurrency guard, and deduplicated `notify-send` alerts).
- Dual-mode refresh: self-contained QML timer for one-click `.plasmoid` / KDE Discover installs, plus optional `systemd --user` service & timer via `install.sh`.
- Configurable auto-refresh interval (`2–120 min`), display style, remaining/used percentage mode, pool visibility, and color thresholds.
- `.plasmoid` packaging script (`scripts/package-plasmoid.sh`), Python unit tests (`tests/test_collector.py`), and GitHub Actions CI + Release workflows.
