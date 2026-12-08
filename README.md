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

---

## Features

| Feature | Status |
|---|---|
| Rofi-based DOTS selector at login | ✅ Stable |
| Per-DOTS configuration isolation | ✅ Stable |
| Global configuration protection | ✅ Stable |
| Install DOTS from a local directory | ✅ Stable |
| Remove DOTS with confirmation | ✅ Stable |
| Local backup / restore (tar.gz) | ✅ Stable |
| DOTS! Manager menu | ✅ Stable |
| Doctor / validation commands | ✅ Stable |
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

Choose `[1] Install DOTS! Manager`.

### What the installer does

1. Detects your Linux distribution.
2. Installs missing dependencies through `sudo pacman`.
3. Creates `~/.local/share/dots-manager/` with runtime, registry, logs, and backups.
4. Registers a new SDDM session entry without modifying SDDM configuration.
5. Creates CLI symlinks in `~/.local/bin/`.
6. Validates the installation and prints a summary.

### After Installation

1. Log out of Hyprland.
2. At SDDM, select **DOTS! Manager (Hyprland)**.
3. A Foot terminal opens with a base session.
4. Install your first DOTS:

```bash
dots-manager install-local /path/to/your-dots
```

5. Once installed, use `SUPER+D` to open the DOTS selector, or access it automatically at login.

If `~/.local/bin` is not in your PATH, add this to `~/.bashrc`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

---

## Usage

### Command Line Interface (CLI)

```bash
dots-manager list
dots-manager install-local <directory>
dots-manager remove <name>
dots-manager launch <name> [--dry-run]
dots-manager run <name> -- <command...>
dots-manager env <name>
dots-manager backup [<name>]
dots-manager restore <file.tar.gz>
dots-manager selector
dots-manager manager
dots-manager protect list
dots-manager protect check <path>
dots-manager doctor
```

| Command | Description |
|---|---|
| `list` | List installed DOTS |
| `install-local` | Install DOTS from a local directory |
| `remove` | Remove an installed DOTS |
| `launch` | Set the target DOTS |
| `run` | Execute a command inside a DOTS environment |
| `env` | Display the DOTS environment |
| `backup` | Create a local backup |
| `restore` | Restore a backup |
| `selector` | Open the Rofi selector |
| `manager` | Open the manager menu |
| `protect list` | Show protected global paths |
| `protect check` | Check whether a path is protected |
| `doctor` | Validate runtime dependencies |

### Graphical Interface

- **DOTS Selector** — Rofi-based menu for selecting installed DOTS.
- **DOTS! Manager** — Rofi-based interface for installation, removal, backup, and restore.

---

## How Configuration Isolation Works

Every DOTS gets its own independent configuration environment.

When a DOTS is launched, DOTS! Manager sets:

```bash
XDG_CONFIG_HOME=~/.local/share/dots-manager/dots/<Name>/config
XDG_STATE_HOME=~/.local/share/dots-manager/dots/<Name>/state
XDG_CACHE_HOME=~/.local/share/dots-manager/dots/<Name>/cache
XDG_DATA_DIRS=~/.local/share/dots-manager/dots/<Name>/data:$XDG_DATA_DIRS

DOTS_MANAGER_DOT_NAME=<Name>
DOTS_MANAGER_DOT_ROOT=~/.local/share/dots-manager/dots/<Name>

PATH=~/.local/share/dots-manager/dots/<Name>/bin:$PATH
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

## DOTS Manifest (`dots-manager.json`)

Every DOTS is a directory containing a `dots-manager.json` manifest and a `config/` tree.

### Directory Structure

```text
MyDots/
├── dots-manager.json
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
~/.config/dots-manager/protected.paths
```

### SDDM Protection

**SDDM configuration is never modified.**

DOTS! Manager registers its own session entry:

```text
~/.local/share/wayland-sessions/dots-manager.desktop
```

Removing this file removes the DOTS! Manager session entry. SDDM itself remains untouched.

---

## Directory Layout

```text
~/.local/share/dots-manager/
├── VERSION
├── registry.json
├── state/
│   ├── current
│   └── target
├── logs/
│   └── dots-manager.log
├── backups/
├── settings/
├── cache/
├── bin/
│   ├── dots-manager
│   ├── dots-manager-launch
│   ├── dots-manager-selector
│   └── dots-manager-ui
├── core/
│   ├── lib/
│   │   ├── core.sh
│   │   ├── env.sh
│   │   └── dots.sh
│   ├── selector/
│   ├── manager/
│   ├── protection/
│   └── config/
└── dots/
    ├── _dots-manager-base/
    │   ├── dots-manager.json
    │   └── config/
    └── <YourDots>/
        ├── dots-manager.json
        ├── config/
        ├── data/
        ├── state/
        └── cache/
```

Additional user-level paths:

```text
~/.local/bin/dots-manager* → CLI symlinks
~/.local/share/wayland-sessions/dots-manager.desktop
~/.config/dots-manager/protected.paths
```

---

## Uninstallation

Run:

```bash
cd DOTS-Manager
./install.sh
```

Choose `[4] Uninstall DOTS! Manager`.

### Manual Uninstallation

```bash
rm -f ~/.local/bin/dots-manager*
rm -f ~/.local/share/wayland-sessions/dots-manager.desktop
rm -rf ~/.local/share/dots-manager
```

Your `~/.config` is never touched.

DOTS directories and backups can be preserved or removed according to your preference.

---

## Backup & Restore

DOTS! Manager uses local `tar.gz` archives.

```bash
dots-manager backup
dots-manager backup MyDots

dots-manager restore ~/.local/share/dots-manager/backups/MyDots-20250101-120000.tar.gz
```

No Git. No cloud. No accounts.

Your backups stay on your local machine.

---

## Troubleshooting

**`dots-manager: command not found`**

Add `~/.local/bin` to your PATH:

```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

**DOTS! Manager session does not appear in SDDM**

Check whether this file exists:

```bash
~/.local/share/wayland-sessions/dots-manager.desktop
```

Verify that its `Exec=` entry points to an existing executable.

**Selector does not appear at login**

Make sure you selected **DOTS! Manager (Hyprland)** instead of your regular Hyprland session.

Alternatively, add this to your DOTS Hyprland configuration:

```ini
exec-once = dots-manager selector
```

**Switching DOTS has no visible effect**

Hyprland fixes `XDG_CONFIG_HOME` at process startup. Log out and back in after selecting another DOTS.

**Protected global configuration change detected**

This is intentional. The offending manifest entry is skipped, logged, and reported.

**Rofi menu is empty**

No user DOTS have been installed yet. From the base Foot terminal:

```bash
dots-manager install-local /path/to/your-dots
```

**Logs**

```text
~/.local/share/dots-manager/logs/dots-manager.log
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
