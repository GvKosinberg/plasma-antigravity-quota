# Contributing

Contributions, bug reports, and UI polish PRs are welcome!

## Local development loop

1. Run collector unit tests:
   ```bash
   python3 -m unittest discover -s tests -v
   ```
2. Upgrade the local plasmoid package after editing QML:
   ```bash
   kpackagetool6 --type Plasma/Applet --upgrade plasmoid/io.github.gvkosinberg.agyquota
   ```
3. Preview standalone without restarting your Plasma shell (prints QML warnings directly to stdout/stderr):
   ```bash
   plasmawindowed io.github.gvkosinberg.agyquota
   ```
4. Reload your live Plasma panel when satisfied:
   ```bash
   systemctl --user restart plasma-plasmashell.service
   ```
5. Build and test the `.plasmoid` archive:
   ```bash
   ./scripts/package-plasmoid.sh
   ```

## Guidelines

- **Official interfaces only:** Keep data collection strictly on official `agy` CLI commands — do not scrape local language-server ports, read keyring tokens directly, or call undocumented internal APIs.
- **Zero external Python dependencies:** Keep `agy-quota-collect.py` stdlib-only so one-click `.plasmoid` installs work out of the box on any Plasma 6 distro.
- **Plasma 6 QML compatibility:** Ensure all QML files load cleanly in `plasmawindowed` without runtime warnings.
