# DOTS! Manager

<div align="center">
  <img src="assets/banner.png" width="100%" alt="DOTS! Manager Banner">
</div>

<div align="center">

**Welcome to the Era of Limitless Linux Customization.**

*Dot Management System for Arch Linux + Hyprland*

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Arch Linux](https://img.shields.io/badge/Arch_Linux-supported-blue?logo=archlinux)](https://archlinux.org)
[![Hyprland](https://img.shields.io/badge/Hyprland-compatible-58E1FF?logo=hyprland)](https://hyprland.org)

</div>

---

## What is DOTS! Manager?

**DOTS! Manager** is a lightweight Multi-DOTS Session Manager for Arch Linux + Hyprland.

It allows you to install, manage, and switch between multiple independent Hyprland desktop configurations ("DOTS") on a single Linux installation — without reinstalling your OS, overwriting your existing `~/.config`, or modifying your SDDM configuration.

Build your own desktop experience. Keep every setup independent. Switch whenever you want.

## Why DOTS! Manager?

Linux users who enjoy ricing often accumulate multiple Hyprland setups:

- A daily-use desktop.
- A minimal desktop.
- An experimental desktop.
- A completely different visual identity.

Managing these configurations traditionally means overwriting `~/.config`, repeatedly changing settings, or maintaining fragile symlink systems.

DOTS! Manager solves this through **isolated configuration environments**, activated per session using `XDG_CONFIG_HOME`.

Nothing is copied over your existing setup. Nothing is overwritten without permission.

### Core Principles

- One Linux installation, one shared package environment.
- Multiple independent DOTS, each with its own visual identity.
- Global system configurations are protected.
- Local-first and offline-friendly.
- No databases, daemons, cloud services, or accounts.
- One unified interface — no separate selector/manager apps.

---

## Features

| Feature | Status |
|---|---|
| Unified **DOTS! Manager** UI (grid + settings) | ✅ Stable |
| Rofi grid layout — large tiles, auto-fit columns | ✅ Stable |
| Settings submenu (Import / Adopt / Backup / Restore / Remove / List / Check / Protect / Reset) | ✅ Stable |
| Per-DOTS configuration isolation | ✅ Stable |
| Global configuration protection | ✅ Stable |
| Install DOTS from a local directory (`import`) | ✅ Stable |
| Auto-generate manifest (`adopt`) | ✅ Stable |
| Remove DOTS with confirmation | ✅ Stable |
| Local backup / restore (tar.gz) | ✅ Stable |
| Doctor / validation commands | ✅ Stable |
| Terminal fallback when Rofi is unavailable | ✅ Stable |
| Remote DOTS import (URL, archive) | 🚧 Planned |
| DOTS auto-update | 🚧 Planned |
| DOTS marketplace / registry | 🚧 Planned |

Features not marked as stable are not yet implemented. Planned features are explicitly marked as unavailable in the manager interface.

---

## Requirements

- **Arch Linux** — primary target.
- Arch-based distributions: CachyOS, EndeavourOS, Manjaro, and others, with compatibility warnings.
- **Hyprland**
- **SDDM**
- **Rofi** — Wayland-compatible build.
- **Foot** terminal.
- **jq**
- **Bash** ≥ 5.0.

Optional but recommended: `rsync` for faster DOTS copying.

### Dependencies

Packages installed automatically if missing:

```bash
sudo pacman -S --needed hyprland rofi foot jq
```

---

## Installation

Run as a **normal user. Never execute the installer with sudo.**

```bash
git clone https://github.com/khidir0mmku/DOTS-Manager.git
cd DOTS-Manager
chmod +x install.sh
./install.sh
```

Choose `[1] Install DOTS!`.

### What the installer does

1. Detects your Linux distribution.
2. Installs missing dependencies through `sudo pacman`.
3. Creates `~/.local/share/DOTS!/` with runtime, registry, logs, and backups.
4. Prepares `_dots-base` — the internal blank session used to launch the selector (not shown as a user DOTS).
5. Registers an SDDM session entry at `/usr/share/wayland-sessions/dots.desktop` (falls back to `~/.local/share/wayland-sessions/` if system write fails). Your SDDM configuration itself is not modified.
6. Creates CLI symlinks in `~/.local/bin/`.
7. Validates the installation and prints a summary.

### After Installation

1. Log out of Hyprland.
2. At SDDM, select **DOTS! (Hyprland)**.
3. A blank session opens, then the **DOTS! Manager** grid appears.
4. Install your first DOTS. From the terminal:

```bash
dots import /path/to/your-dots
# or if the directory has no dots.json:
dots adopt /path/to/your-dots
dots import /path/to/your-dots
```

5. Reload the manager — your DOTS appears as a big tile in the grid.

If `~/.local/bin` is not in your PATH, add this to `~/.bashrc`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

To open the DOTS! Manager from a running DOTS, bind it in your Hyprland config:

```ini
bind = SUPER, D, exec, dots
```

---

## Usage

### Command Line Interface (CLI)

`dots` is the primary command. `dots-manager` and `dots-selector` are equivalent aliases.

```bash
dots                               # opens DOTS! Manager (grid)
dots list
dots import <directory>            # alias for install-local
dots install-local <directory>
dots adopt <directory>
dots remove <name>
dots launch <name> [--dry-run]
dots run <name> -- <command...>
dots env <name>
dots backup [<name>]
dots restore <file.tar.gz>
dots selector                      # same as 'dots'
dots manager                       # same as 'dots'
dots protect list
dots protect check <path>
dots doctor
dots version
```

| Command | Description |
|---|---|
| *(no argument)* | Open DOTS! Manager (grid + settings) |
| `list` | List installed DOTS |
| `import` / `install-local` | Install DOTS from a local directory |
| `adopt` | Auto-generate `dots.json` for a DOTS directory |
| `remove` | Remove an installed DOTS |
| `launch` | Set the target DOTS |
| `run` | Execute a command inside a DOTS environment |
| `env` | Display the DOTS environment |
| `backup` | Create a local backup |
| `restore` | Restore a backup |
| `selector` / `manager` | Open DOTS! Manager |
| `protect list` | Show protected global paths |
| `protect check` | Check whether a path is protected |
| `doctor` | Validate runtime dependencies |

### Graphical Interface

DOTS! Manager has **one unified Rofi UI**:

- **Top area** — Grid of DOTS tiles. One tile per installed DOTS. The current DOTS is marked `★`, a pending selection is marked `◉`.
- **Grid layout** — 1 DOTS → 1 tile, up to 4 DOTS → 4 columns, more than 4 → 4 columns × N rows. Auto-fit.
- **Pending banner** — When a DOTS is selected, `⚡ APPLY → <name>` appears at the top of the grid. Click it to log out and switch.
- **Settings** — Opens the Settings submenu (see below).
- **Exit to SDDM** — Cancels any pending selection and logs out.

#### Settings submenu

| Item | Action |
|---|---|
| 📥 Import DOTS | Install from a directory (with adopt fallback) |
| 🧩 Adopt DOTS | Auto-generate `dots.json` |
| 📋 List installed DOTS | Show registry |
| 💾 Backup current DOTS | Create a `.tar.gz` snapshot |
| ♻ Restore from backup | Pick a backup and restore it |
| 🗑 Remove DOTS | Remove with confirmation |
| 🩺 Check (doctor) | Validate dependencies |
| 🛡 Protection policy | List protected paths |
| ⟳ Reset session state | Escape hatch — return to boot selector |

#### Terminal fallback

If Rofi or a graphical session is unavailable, the manager falls back to `selector-cli.sh` in the current TTY. Numbers select DOTS, `a` applies, `s` opens Settings, `q` exits the session.

---

## How Configuration Isolation Works

Every DOTS gets its own independent configuration environment.

When a DOTS is launched, DOTS! Manager sets:

```bash
XDG_CONFIG_HOME=~/.local/share/DOTS!/dots/<Name>/config
XDG_STATE_HOME=~/.local/share/DOTS!/dots/<Name>/state
XDG_CACHE_HOME=~/.local/share/DOTS!/dots/<Name>/cache
XDG_DATA_DIRS=~/.local/share/DOTS!/dots/<Name>/data:$XDG_DATA_DIRS

DOTS_DOT_NAME=<Name>
DOTS_DOT_ROOT=~/.local/share/DOTS!/dots/<Name>

PATH=~/.local/share/DOTS!/dots/<Name>/bin:$PATH
```

Then it executes Hyprland.

XDG-aware applications read their configuration from the active DOTS directory instead of your default `~/.config`.

**Your original `~/.config` is never read, modified, moved, or overwritten by the isolation mechanism.**

### Applications That Do Not Respect XDG_CONFIG_HOME

Some applications ignore `XDG_CONFIG_HOME` and use hard-coded configuration paths.

DOTS! Manager handles these through:

1. **Environment Variables** — configured through the DOTS manifest's `env` map.
2. **PATH Shims** — wrapper scripts inside the DOTS `bin/` directory that pass the appropriate configuration arguments.

### Deliberately Shared Directories

The following remain shared by default:

- `$HOME`
- `~/.local/share` application data.
- Shell configuration files (`.bashrc`, `.zshrc`).
- `XDG_RUNTIME_DIR`.

A DOTS requiring additional data isolation can configure:

```json
"isolation": {
  "data": true
}
```

---

## DOTS Manifest (`dots.json`)

Every user DOTS is a directory containing a `dots.json` manifest and a `config/` tree.

### Directory Structure

```text
MyDots/
├── dots.json
├── config/
│   ├── hypr/
│   │   └── hyprland.conf
│   ├── waybar/
│   │   └── config.jsonc
│   └── ...
├── data/
├── bin/
├── state/
└── cache/
```

### Minimal Manifest

```json
{
  "schema": 1,
  "name": "MyDots",
  "version": "1.0.0",
  "description": "My personal Hyprland setup"
}
```

### Full Manifest

```json
{
  "schema": 1,
  "name": "MyDots",
  "version": "1.0.0",
  "description": "My personal Hyprland setup",
  "internal": false,
  "isolation": {
    "data": false
  },
  "dependencies": [
    "hyprland",
    "waybar",
    "rofi",
    "foot"
  ],
  "env": {
    "STARSHIP_CONFIG": "{config}/starship/starship.toml",
    "GTK2_RC_FILES": "{config}/gtk-2.0/gtkrc"
  },
  "files": [],
  "update": {
    "type": "local",
    "source": ""
  }
}
```

> **Note:** `_dots-base` is an *internal* DOTS (`"internal": true`) used only to launch the selector. It is hidden from `dots list`, the grid, and the manager UI. Do not edit or remove it manually.

### Available Placeholders

| Placeholder | Replaced With |
|---|---|
| `{root}` | DOTS root directory |
| `{config}` | DOTS configuration directory |
| `{data}` | DOTS data directory |
| `{state}` | DOTS state directory |
| `{cache}` | DOTS cache directory |

---

## Global Configuration Protection

Global configuration protection is a **core requirement**, not an optional feature.

The following paths are protected by default:

```text
/etc/sddm.conf
/etc/sddm.conf.d
/usr/share/sddm
/usr/lib/sddm
/usr/share/wayland-sessions
/usr/share/xsessions
/etc/systemd
/usr/lib/systemd
/usr/lib/modules
/boot
/etc/fstab
/etc/default/grub
/etc/mkinitcpio.conf
/etc/mkinitcpio.d
/etc/pacman.conf
/etc/pacman.d
/etc/passwd
/etc/shadow
/etc/group
/etc/sudoers
/etc/sudoers.d
/etc/profile.d
/etc/environment
/etc/X11/xorg.conf.d
```

Additionally, these user-shared directories are protected:

```text
~/.config
~/.themes
~/.icons
~/.local/share/themes
~/.local/share/icons
~/.local/share/fonts
~/.local/share/applications
~/.local/share/wayland-sessions
~/.local/share/xsessions
```

Users can add custom protected paths in:

```text
~/.config/DOTS!/protected.paths
```

### SDDM Protection

**SDDM configuration is never modified.**

DOTS! Manager registers its own session entry:

```text
/usr/share/wayland-sessions/dots.desktop
```

If the system path is not writable, it falls back to `~/.local/share/wayland-sessions/dots.desktop` and prints a warning.

Removing this file removes the DOTS! Manager session entry. SDDM itself remains untouched.

---

## Directory Layout

```text
~/.local/share/DOTS!/
├── VERSION
├── registry.json
├── state/
│   ├── current
│   └── target
├── logs/
│   └── dots.log
├── backups/
├── settings/
├── cache/
├── bin/
│   ├── dots
│   ├── dots-selector
│   ├── dots-manager
│   └── dots-launch
├── core/
│   ├── lib/
│   │   ├── core.sh
│   │   ├── env.sh
│   │   └── dots.sh
│   ├── selector/
│   │   ├── selector.sh
│   │   └── selector-cli.sh
│   ├── manager/
│   │   └── manager.sh
│   ├── protection/
│   │   └── protected.conf
│   └── config/
│       └── dots.conf
└── dots/
    ├── _dots-base/              # internal, hidden from UI
    │   ├── dots.json
    │   └── config/hypr/
    │       └── hyprland.conf    # or hyprland.lua
    └── <YourDots>/
        ├── dots.json
        ├── config/
        ├── data/
        ├── state/
        └── cache/
```

Additional user-level paths:

```text
~/.local/bin/dots              → main command
~/.local/bin/dots-selector     → alias
~/.local/bin/dots-manager      → alias
~/.local/bin/dots-launch       → session launcher
/usr/share/wayland-sessions/dots.desktop
~/.config/DOTS!/protected.paths
```

---

## Uninstallation

Run:

```bash
cd DOTS-Manager
./install.sh
```

Choose `[4] Uninstall DOTS!`.

### Manual Uninstallation

```bash
rm -f ~/.local/bin/dots ~/.local/bin/dots-selector \
      ~/.local/bin/dots-manager ~/.local/bin/dots-launch
sudo rm -f /usr/share/wayland-sessions/dots.desktop
rm -f ~/.local/share/wayland-sessions/dots.desktop
rm -rf ~/.local/share/DOTS!
```

Your `~/.config` is never touched.

DOTS directories and backups can be preserved or removed according to your preference (the interactive uninstaller offers to keep them).

---

## Backup & Restore

DOTS! Manager uses local `tar.gz` archives.

```bash
dots backup
dots backup MyDots

dots restore ~/.local/share/DOTS!/backups/MyDots-20250101-120000.tar.gz
```

No Git. No cloud. No accounts.

Your backups stay on your local machine.

---

## Troubleshooting

**`dots: command not found`**

Add `~/.local/bin` to your PATH:

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

**DOTS! session does not appear in SDDM**

Check that the session file exists at one of:

```bash
/usr/share/wayland-sessions/dots.desktop
~/.local/share/wayland-sessions/dots.desktop
```

Verify that its `Exec=` entry points to `~/.local/share/DOTS!/bin/dots-launch`.

**Selector does not appear at login**

Make sure you selected **DOTS! (Hyprland)** at SDDM instead of your regular Hyprland session.

**The grid is empty**

No user DOTS have been installed yet. Open the terminal fallback (or switch to a TTY) and run:

```bash
dots import /path/to/your-dots
```

**Switching DOTS has no visible effect**

Hyprland fixes `XDG_CONFIG_HOME` at process startup. After clicking **⚡ APPLY** (or `dots launch <name>`), log out and back in.

**Protected global configuration change detected**

This is intentional. The offending manifest entry is skipped, logged, and reported. Review the manifest and remove the offending `files[]` entry.

**Rofi theme looks broken or tiles overlap**

Rofi version ≥ 1.7 is recommended. The grid theme auto-adjusts its column count, but very old Rofi builds may ignore `columns:` in the listview.

**Logs**

```text
~/.local/share/DOTS!/logs/dots.log
~/.local/share/DOTS!/logs/selector-boot.log
```

All operations are logged with UTC timestamps.

---

## Design Philosophy

| Principle | Description |
|---|---|
| Simplicity | No unnecessary frameworks, databases, or daemons |
| Native Tools | Bash, jq, tar, pacman, Rofi, and Foot |
| Idempotent | Installer is designed to be safely rerun |
| Non-destructive | Destructive actions require confirmation |
| Transparent | Operations are logged and reported |
| Protective | Global configurations are protected |
| Isolated | Every DOTS owns its configuration environment |
| Unified | One UI — no separate selector/manager |

---

## Contributing

Issues and pull requests are welcome!

Before contributing:

1. Open an issue for non-trivial changes.
2. Follow the existing code style (Bash, minimal dependencies).
3. Test on Arch Linux (primary target) or an Arch-based distribution.
4. Update documentation whenever behavior changes.

---

## License

MIT License — see [LICENSE](LICENSE) for details.

Copyright (c) 2026 Khidir (MMKU).

---

<div align="center">

**DOTS! Manager**

*Your Linux. Your DOTS. Your Freedom.*

Made with ❤️ by MMKU.

</div>
