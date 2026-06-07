# Mullvad VPN — DankMaterialShell Plugin

Control, configure and monitor [Mullvad VPN](https://mullvad.net) directly from your
DankBar and Control Center. A native [DankMaterialShell](https://danklinux.com) plugin
that wraps the `mullvad` CLI and brings the essential features of the official Mullvad
desktop app into your shell.

![type: widget](https://img.shields.io/badge/type-widget-blue) ![requires: mullvad](https://img.shields.io/badge/requires-mullvad-orange)

## Features

Mirrors the core functionality of the normal Mullvad VPN GUI:

- **Bar pill** with live tunnel state (color-coded: green = connected, amber = connecting,
  red = blocked, grey = off) and the connected city/country. Spinning icon while
  connecting/disconnecting.
- **Connect / Disconnect / Reconnect** with a single click.
- **Status card** showing connection state, exit location, public IP (with a Mullvad /
  not-Mullvad indicator) and the active server hostname.
- **Location picker** — searchable list of all countries and cities from
  `mullvad relay list`. Click any entry to switch relay and (re)connect.
- **Quick toggles** for the three settings most people touch:
  - **Kill switch** (lockdown mode) — block traffic when disconnected
  - **Auto-connect** — connect on daemon start
  - **Local network sharing** (LAN)
- **Account footer** — device name and days remaining until your account expires
  (turns red under 5 days).
- **Control Center tile** — quick toggle plus a compact detail panel.
- **Settings** — CLI path, refresh interval, and display options.

## Requirements

- [DankMaterialShell](https://danklinux.com) `>= 0.1.0`
- The Mullvad daemon and CLI (`mullvad`) installed and running, and a logged-in account.

Verify the CLI works first:

```bash
mullvad status
```

## Installation

### Manual

```bash
git clone https://github.com/<you>/dms-mullvad-plugin \
  ~/.config/DankMaterialShell/plugins/MullvadVpn
```

Or copy/symlink this directory into `~/.config/DankMaterialShell/plugins/` so it is named
`MullvadVpn` and contains `plugin.json` at its top level.

Then in DMS:

1. Open **Settings** (`Ctrl+,`) → **Plugins**
2. Click **Scan for Plugins**
3. Enable **Mullvad VPN**
4. Add the widget to your DankBar (Settings → Appearance → DankBar Layout) and/or your
   Control Center.

## Configuration

| Setting | Default | Description |
| --- | --- | --- |
| Mullvad CLI path | `mullvad` | Path to the `mullvad` binary if not on `PATH` |
| Status refresh interval | `5s` | How often the tunnel state is polled |
| Show location in bar | `on` | Show city/country in the pill vs. just On/Off |
| Show IP address | `on` | Show the public IP in the popout |

## How it works

The plugin shells out to the official `mullvad` CLI via DMS's debounced `Proc.runCommand`:

- `mullvad status -j` — tunnel state (parsed from JSON)
- `mullvad relay list` — location list for the picker
- `mullvad connect | disconnect | reconnect`
- `mullvad relay set location <country> [city]`
- `mullvad lockdown-mode set on|off`, `auto-connect set on|off`, `lan set allow|block`
- `mullvad account get` — device name and expiry

No secrets are stored by the plugin; it only reads what the CLI already exposes locally.

## Credits

Plugin structure inspired by the DMS plugin ecosystem:
[dms-adguard-vpn-plugin](https://github.com/bernardopg/dms-adguard-vpn-plugin),
[dms-plugins](https://github.com/Dadangdut33/dms-plugins),
[DMS-PangolinPlugin](https://github.com/RiceaRaul/DMS-PangolinPlugin).

## License

MIT — see [LICENSE](LICENSE).
