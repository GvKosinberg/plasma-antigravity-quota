# Antigravity Quota — KDE Plasma 6 Plasmoid

[![CI](https://github.com/GvKosinberg/plasma-antigravity-quota/actions/workflows/ci.yml/badge.svg)](https://github.com/GvKosinberg/plasma-antigravity-quota/actions/workflows/ci.yml)
[![KDE Plasma 6](https://img.shields.io/badge/KDE-Plasma%206-1d99f3?logo=kdeplasma&logoColor=white)](https://kde.org/plasma-desktop/)
[![License: MIT](https://img.shields.io/badge/License-MIT-4c1)](LICENSE)

A lightweight, native **KDE Plasma 6** panel widget that tracks your **Google Antigravity / Gemini** model quota limits (5-hour and weekly pools) and AI Credits balance using only the **official Antigravity CLI (`agy`)**.

> **Zero unofficial endpoints, zero token scraping.** All data comes directly from the official `agy -p "/usage" --output-format json` and `/credits` commands (0 tokens consumed, no conversations created).

<p align="center">
  <img src="docs/screenshots/panel.png" alt="Antigravity Quota compact panel view showing Gemini icon, 5h and 7d progress bars, and percentages" /><br/>
  <sub>Compact panel view (progress bars + percentages mode; rings + percentages also available)</sub>
</p>

<p align="center">
  <img src="docs/screenshots/popup.png" width="420" alt="Antigravity Quota expanded popup showing circular gauges, Gemini and Claude/GPT progress bars, and reset countdowns" /><br/>
  <sub>Expanded popup view on KDE Plasma 6 (Breeze Dark)</sub>
</p>

---

## Features

- **Panel compact view:** Crisp Gemini sparkle badge alongside GPU-antialiased vector progress rings + percentages (or switchable to stacked progress bars + percentages, or compact rings only). Adapts to both horizontal and vertical panels; middle-click triggers a refresh.
- **Detailed popup:** Full-width 2-column circular gauges for Gemini `5h` and `7d` pools, detailed progress bars for Gemini and Claude/GPT (3P) Antigravity pools, live local reset countdowns, AI Credits count, and a rate-limited manual Refresh button.
- **Self-contained & dual-mode:**
  - **One-click `.plasmoid` / KDE Discover install:** Runs its bundled Python collector automatically on your configured interval with file-lock deduplication (`fcntl.flock`).
  - **Optional `systemd --user` timer (`./install.sh`):** Offloads polling to a background user timer (`agy-quota.timer`) that keeps `~/.cache/agy-quota/status.json` fresh even when the popup is closed.
- **Resilient & private:** Atomic `0600` JSON cache, preserves last-known values with a cached indicator when offline, and never touches OAuth tokens directly.
- **Desktop notifications:** Optional `notify-send` alerts when Gemini quota drops to warning (≤20%) or critical (≤5%), deduplicated per reset window.

---

## Requirements

- **KDE Plasma 6** (`6.0+`, tested on Plasma `6.6.7` / Kubuntu `26.04`)
- **Python 3.10+** (standard library only — no third-party pip packages)
- **Official Antigravity CLI (`agy`)** signed in to your Google account:
  ```bash
  curl -fsSL https://antigravity.google/cli/install.sh | bash
  agy --version
  ```
  *(If you are already signed in to the Antigravity App or IDE on Linux, `agy` reuses your existing keyring session automatically; otherwise run `agy` once to sign in.)*
- *(Optional)* `libnotify-bin` (`notify-send`) for low-quota desktop alerts.

---

## Installation

### Option A: From `.plasmoid` package (KDE Store / GitHub Releases)

Download `plasma-antigravity-quota-v1.0.0.plasmoid` from [GitHub Releases](https://github.com/GvKosinberg/plasma-antigravity-quota/releases) (or install directly from **KDE Discover / Add Widgets → Get New Widgets** once listed) and install with:

```bash
kpackagetool6 --type Plasma/Applet --install plasma-antigravity-quota-v1.0.0.plasmoid
```

Then right-click your Plasma panel → **Add or Manage Widgets…** → search **Antigravity Quota**.

### Option B: From source with `systemd --user` timer (Recommended for Linux power users)

```bash
git clone https://github.com/GvKosinberg/plasma-antigravity-quota.git
cd plasma-antigravity-quota
./install.sh
```

This installs (without `sudo`):
- Collector script → `~/.local/bin/agy-quota-collect`
- `systemd --user` units → `~/.config/systemd/user/agy-quota.{service,timer}`
- KDE Plasma 6 plasmoid → `~/.local/share/plasma/plasmoids/io.github.gvkosinberg.agyquota/`

Right-click your Plasma panel → **Add or Manage Widgets…** → search **Antigravity Quota**.

---

## Configuration

Right-click the widget → **Configure Antigravity Quota…**:

| Setting | Default | Description |
| --- | --- | --- |
| **Panel display style** | Progress rings + % | Switch between rings + %, stacked progress bars + %, or compact rings only |
| **Provider badge** | Enabled | Show or hide the Gemini sparkle icon in the panel |
| **Percentage mode** | Remaining quota (%) | Display remaining `%` or used `%` |
| **Auto-refresh interval** | `5 min` | `2–120 min`; automatically updates both standalone polling and the `systemd --user` timer drop-in |
| **Claude/GPT (3P) pool** | Popup only | Optionally add the Antigravity 3P pool to the panel or hide it from the popup |
| **Color thresholds** | `25%` / `10%` | Custom amber warning and red critical thresholds (evaluated on remaining `%`) |

### Desktop notifications

Low-quota `notify-send` alerts are deduplicated per `(bucket, reset_time, severity)` and can be tuned in `~/.config/agy-quota/config.json`:

```json
{
  "enabled": true,
  "warn_threshold": 20,
  "critical_threshold": 5,
  "include_3p": false
}
```

---

## Building a `.plasmoid` Package

```bash
./scripts/package-plasmoid.sh
# Outputs: dist/plasma-antigravity-quota-v1.0.0.plasmoid
```

## Troubleshooting

- **"Antigravity CLI (agy) not found"**: Install `agy` via the official installer (`~/.local/bin/agy`) and confirm `agy -p "/usage" --output-format json` succeeds in a terminal.
- **Widget doesn't appear right after install/upgrade**: Reload Plasma without closing your apps:
  ```bash
  systemctl --user restart plasma-plasmashell.service
  ```
- **Inspect background logs (systemd mode)**:
  ```bash
  systemctl --user status agy-quota.timer agy-quota.service
  journalctl --user -u agy-quota.service -n 30
  ```

---

## Uninstall

If installed via `./install.sh`:
```bash
./uninstall.sh
```

If installed via `.plasmoid` / Discover:
```bash
kpackagetool6 --type Plasma/Applet --remove io.github.gvkosinberg.agyquota
rm -rf ~/.cache/agy-quota
```

---

## License & Disclaimer

Released under the [MIT License](LICENSE).

This is an independent open-source project and is not affiliated with, endorsed by, or sponsored by Google LLC or the KDE community. Google Antigravity and Gemini are trademarks of Google LLC.
