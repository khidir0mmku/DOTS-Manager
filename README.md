# KDS — Khidir DOTS System

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Arch Linux](https://img.shields.io/badge/Arch_Linux-supported-blue?logo=archlinux)](https://archlinux.org)
[![Hyprland](https://img.shields.io/badge/Hyprland-compatible-58E1FF?logo=hyprland)](https://hyprland.org)

> A lightweight Multi-DOTS Session Manager for Arch Linux + Hyprland.

KDS lets you install, manage, and switch between multiple independent Hyprland desktop configurations ("DOTS") on a single Arch Linux installation — without reinstalling the OS, without touching your `~/.config`, and without modifying SDDM.

---

## Why KDS?

Linux users who enjoy ricing often accumulate several Hyprland setups: one for daily use, one minimal, one experimental. Switching between them normally means overwriting `~/.config`, re-doing keybinds, or maintaining fragile symlink farms.

KDS solves this by giving each DOTS **its own isolated configuration tree**, activated per-session via `XDG_CONFIG_HOME`. Nothing is copied over your existing setup. Nothing is overwritten without permission.

**Core principles:**

- One Arch installation, one shared package environment
- Multiple independent DOTS, each with its own visual identity
- Global system configurations (SDDM, systemd, boot, pacman) are **never** touched
- Local-first and offline-friendly
- No databases, no daemons, no cloud, no accounts

---

## Features

| Feature | Status |
|---|---|
| Rofi-based DOTS selector at login | ✅ Stable |
| Per-DOTS configuration isolation (`XDG_CONFIG_HOME`) | ✅ Stable |
| Global configuration protection (SDDM, systemd, boot, …) | ✅ Stable |
| Install DOTS from a local directory | ✅ Stable |
| Remove DOTS with confirmation | ✅ Stable |
| Local backup / restore (tar.gz) | ✅ Stable |
| KDS Manager menu (Rofi + CLI fallback) | ✅ Stable |
| Doctor / validation commands | ✅ Stable |
| Remote DOTS import (URL, archive) | 🚧 Planned |
| DOTS auto-update | 🚧 Planned |
| DOTS marketplace / registry | 🚧 Planned |

If a feature is not listed as stable, **it is not implemented**. The manager menu marks planned features explicitly with `[not yet available]`.

---

## Requirements

- **Arch Linux** (primary target)
- Arch-based distributions are supported: CachyOS, EndeavourOS, Manjaro, and other derivatives — with a compatibility warning
- **Hyprland**
- **SDDM** (KDS never modifies it — it only adds a session entry)
- **Rofi** (Wayland-compatible build)
- **Foot** terminal
- **jq**
- **bash** ≥ 5.0

Optional but recommended: `rsync` (faster DOTS copying).

Packages installed automatically if missing:

```bash
sudo pacman -S --needed hyprland rofi foot jq
```

---

## Installation

Run as a **normal user** (never with `sudo`):

```bash
git clone https://github.com/khidir0mmku/kDS.git
cd kDS
chmod +x install.sh
./install.sh
```

Choose `[1] Install KDS`.

The installer will:

1. Detect your distribution (Arch or Arch-based)
2. Install missing packages via `sudo pacman`
3. Create `~/.local/share/KDS/` with runtime, registry, logs, backups
4. Register a new SDDM session entry (SDDM configuration itself is untouched)
5. Symlink `kDS`, `kDS-selector`, `kDS-manager`, `kDS-launch` into `~/.local/bin/`
6. Validate the installation and print a summary

### After installation

1. **Log out** of Hyprland
2. At SDDM, choose the **KDS (Hyprland)** session
3. A Foot terminal opens with a base session — install your first DOTS from there:

```bash
kDS install-local /path/to/your-dots
```

4. Once a DOTS is installed, `SUPER+D` opens the Rofi selector, or it appears automatically on login

If `~/.local/bin` is not in your `PATH`, add to `~/.bashrc`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

---

## Usage

### Command line

```bash
kDS list                          # list installed DOTS
kDS install-local <directory>     # install a DOTS from a local folder
kDS remove <name>                 # remove a DOTS (asks for confirmation)
kDS launch <name> [--dry-run]     # set the target DOTS (apply on next login)
kDS run <name> -- <command...>    # run a command inside a DOTS environment
kDS env <name>                    # print the environment that activates a DOTS
kDS backup [<name>]               # create a local tar.gz backup
kDS restore <file.tar.gz>         # restore a backup
kDS selector                      # open the Rofi selector
kDS manager                       # open the KDS Manager menu
kDS protect list                  # show protected global paths
kDS protect check <path>          # exit 0 if protected
kDS doctor                        # check runtime dependencies
```

### Graphical

- **KDS Selector** — Rofi menu, appears at login or via `SUPER+D`
- **KDS Manager** — Rofi menu for install/remove/backup/restore

---

## How configuration isolation works

When a DOTS is launched, KDS sets:

```bash
XDG_CONFIG_HOME=~/.local/share/KDS/dots/<Name>/config
XDG_STATE_HOME=~/.local/share/KDS/dots/<Name>/state
XDG_CACHE_HOME=~/.local/share/KDS/dots/<Name>/cache
XDG_DATA_DIRS=~/.local/share/KDS/dots/<Name>/data:$XDG_DATA_DIRS
KDS_DOT_NAME=<Name>
KDS_DOT_ROOT=~/.local/share/KDS/dots/<Name>
PATH=~/.local/share/KDS/dots/<Name>/bin:$PATH   # only if bin/ exists
```

Then `exec Hyprland`. Every XDG-aware application (Hyprland itself, Waybar, Foot, Rofi, GTK 3/4, Starship) reads from the DOTS directory, not from `~/.config`.

**`~/.config` is never read, never written, never moved.** Your original configuration stays exactly where it was.

### Applications that do not respect XDG_CONFIG_HOME

Some applications ignore `XDG_CONFIG_HOME` and read config only from flags or hard-coded paths. KDS handles these two ways:

1. **Environment variables** — set via the DOTS manifest's `env` map (e.g., `STARSHIP_CONFIG`, `GTK2_RC_FILES`)
2. **PATH shims** — a small wrapper script inside the DOTS's `bin/` directory (e.g., `bin/waybar` that passes `-c` and `-s` flags)

### Deliberately shared (documented)

These are user *data*, not DOTS-managed desktop configuration, so KDS leaves them shared:

- `$HOME` itself
- `~/.local/share` app data (Steam, browsers, editors)
- Shell rc files (`.bashrc`, `.zshrc`)
- `XDG_RUNTIME_DIR`

A DOTS that needs full data isolation can set `"isolation": { "data": true }` in its manifest.

---

## DOTS manifest (`kDS.json`)

Every DOTS is a directory containing a `kDS.json` manifest and a `config/` tree.

```
MyDots/
├── kDS.json
├── config/               ← becomes XDG_CONFIG_HOME
│   ├── hypr/hyprland.conf
│   ├── waybar/config.jsonc
│   └── ...
├── data/                 ← optional, becomes XDG_DATA_DIRS entry
├── bin/                  ← optional, becomes PATH entry
└── state/, cache/        ← created automatically
```

Minimal manifest:

```json
{
  "schema": 1,
  "name": "MyDots",
  "version": "1.0.0",
  "description": "My personal Hyprland setup"
}
```

Full manifest:

```json
{
  "schema": 1,
  "name": "MyDots",
  "version": "1.0.0",
  "description": "My personal Hyprland setup",
  "internal": false,
  "isolation": { "data": false },
  "dependencies": ["hyprland", "waybar", "rofi", "foot"],
  "env": {
    "STARSHIP_CONFIG": "{config}/starship/starship.toml",
    "GTK2_RC_FILES": "{config}/gtk-2.0/gtkrc"
  },
  "files": [],
  "update": { "type": "local", "source": "" }
}
```

Placeholder substitution in `env` values:

| Placeholder | Replaced with |
|---|---|
| `{root}` | `~/.local/share/KDS/dots/<Name>` |
| `{config}` | `…/<Name>/config` |
| `{data}` | `…/<Name>/data` |
| `{state}` | `…/<Name>/state` |
| `{cache}` | `…/<Name>/cache` |

---

## Global configuration protection

This is a **hard requirement**, not a courtesy.

The following paths are protected by default. Any DOTS manifest attempting to modify them is skipped, logged, and reported to the user:

```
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

**Additionally**, these user-shared directories are protected:

```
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

Users can add their own protected paths in `~/.config/KDS/protected.paths`.

**SDDM is never modified.** KDS adds a session file to `~/.local/share/wayland-sessions/kDS.desktop`, which SDDM reads as a new session. Removing that file removes the session. SDDM itself remains untouched.

---

## Directory layout

```
~/.local/share/KDS/
├── VERSION
├── registry.json                # installed DOTS registry
├── state/{current,target}       # session state
├── logs/kDS.log                 # operation log
├── backups/                     # DOTS backups (tar.gz)
├── settings/, cache/
├── bin/
│   ├── kDS
│   ├── kDS-launch
│   ├── kDS-selector
│   └── kDS-manager
├── core/
│   ├── lib/{core,env,dots}.sh
│   ├── selector/selector.sh
│   ├── manager/manager.sh
│   ├── protection/protected.conf
│   └── config/kDS.conf
└── dots/
    ├── _kDS-base/               # internal fallback session
    │   ├── kDS.json
    │   └── config/hypr/hyprland.conf
    └── <YourDots>/
        ├── kDS.json
        ├── config/
        ├── data/
        ├── state/
        └── cache/

~/.local/bin/kDS* → symlinks to ~/.local/share/KDS/bin/*
~/.local/share/wayland-sessions/kDS.desktop → SDDM session entry
~/.config/KDS/protected.paths → user protection additions
```

---

## Uninstallation

```bash
cd kDS
./install.sh
# choose [4] Uninstall KDS
```

Or manually:

```bash
rm -f ~/.local/bin/{kDS,kDS-selector,kDS-manager,kDS-launch}
rm -f ~/.local/share/wayland-sessions/kDS.desktop
rm -rf ~/.local/share/KDS
```

Your `~/.config` is never touched. DOTS directories under `~/.local/share/KDS/dots/` can be preserved or removed as you choose (the installer asks).

---

## Backup and restore

KDS uses local `tar.gz` archives only.

```bash
kDS backup                        # backup the current DOTS
kDS backup MyDots                 # backup a specific DOTS
kDS restore ~/.local/share/KDS/backups/MyDots-20250101-120000.tar.gz
```

No Git, no cloud, no accounts. Backups live in `~/.local/share/KDS/backups/`.

---

## Troubleshooting

**`kDS: command not found`**
Add `~/.local/bin` to your `PATH`:
```bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

**KDS session does not appear in SDDM**
Verify `~/.local/share/wayland-sessions/kDS.desktop` exists and `Exec=` points to an existing file. Re-run `[2] Repair KDS`.

**Selector does not appear at login**
You are logging into the regular Hyprland session, not the KDS session. At SDDM, choose **KDS (Hyprland)**. Alternatively, add `exec-once = kDS-selector` to your DOTS's Hyprland config.

**Switching DOTS has no visible effect**
This is correct behavior. Hyprland fixes `XDG_CONFIG_HOME` at process start — log out and back in after selecting a new DOTS.

**"Protected global configuration change detected"**
Working as designed. The offending manifest entry is skipped and reported. It is never applied.

**Rofi menu is empty**
No user DOTS are installed yet. From the Foot base terminal: `kDS install-local /path/to/dots`.

**Logs**
`~/.local/share/KDS/logs/kDS.log` — all operations are logged with UTC timestamps.

---

## Design philosophy

- **Simplicity over features** — no databases, no daemons, no cloud, no framework
- **Native tools only** — `bash`, `jq`, `tar`, `pacman`, `rofi`, `foot`
- **Idempotent installer** — safe to run many times
- **Non-destructive** — every destructive action requires confirmation
- **Transparent** — logs everything, reports everything
- **Protective** — never modifies global configuration without permission
- **Isolated** — each DOTS owns its configuration, nothing else

---

## Contributing

Issues and pull requests are welcome. Please:

1. Open an issue first for non-trivial changes
2. Match the existing code style (Bash, no unnecessary dependencies)
3. Test on Arch Linux (primary target) or a derivative
4. Update documentation if behavior changes

---

## License

MIT License — see [LICENSE](LICENSE) for details.

Copyright (c) 2025 Khidir (MMKU)

---

## Acknowledgments

Documentation drafted with AI assistance and reviewed/edited by the author.
