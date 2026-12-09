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

## 🚀 Quick Start

**DOTS! Manager** is a lightweight tool that lets you install, manage, and switch between multiple independent Hyprland desktop setups (called "DOTS") on a single Arch Linux system. No more overwriting your `~/.config`, messing with fragile symlinks, or reinstalling your OS!

### 1. Install
Run the installer as a **normal user** (never use `sudo` for the script itself):

```bash
git clone https://github.com/khidir0mmku/DOTS-Manager.git
cd DOTS-Manager
chmod +x install.sh
./install.sh
```
Select `[1] Install DOTS!` from the terminal menu.

### 2. Add Your First DOTS
Got a Hyprland config folder? Import it directly:
```bash
dots import /path/to/your-hyprland-config
```
*(Note: If your folder doesn't have a `dots.json` manifest yet, run `dots adopt /path/to/folder` first, then import it).*

### 3. Switch & Manage
Log out of your current session. At the SDDM login screen, select **DOTS! (Hyprland)**. A beautiful grid will appear, letting you pick your setup. 

To open the manager anytime from your terminal or inside Hyprland:
```bash
dots
```

### 📋 Essential Commands Cheat Sheet
| Command | What it does |
| :--- | :--- |
| `dots` | Opens the graphical DOTS! Manager. |
| `dots import <dir>` | Installs a DOTS from a local folder. |
| `dots adopt <dir>` | Auto-generates a manifest for a raw config folder. |
| `dots list` | Lists all your installed DOTS. |
| `dots backup` | Creates a safe `.tar.gz` backup of your current setup. |
| `dots app-isolation` | Opens the GUI to manage separated vs. shared app configs. |
| `dots doctor` | Checks if all dependencies are installed correctly. |

---

## 📖 What is DOTS! Manager?

Linux users who enjoy "ricing" often accumulate multiple Hyprland setups: a daily driver, a minimal workspace, an experimental layout, or a completely different visual identity. 

Traditionally, managing these means overwriting `~/.config` or maintaining fragile symlink scripts. **DOTS! Manager solves this through isolated configuration environments.** 

When you launch a DOTS, the system temporarily points `XDG_CONFIG_HOME` to that specific DOTS folder. Nothing is copied over your existing setup, and nothing is overwritten without your permission.

### Core Principles
- **One OS, Many Desktops:** Keep every setup completely independent.
- **Safe & Protected:** Global system configurations are strictly protected from accidental changes.
- **Local-First:** No databases, daemons, cloud services, or accounts required.
- **Unified Interface:** One beautiful Rofi grid for selecting, managing, and configuring.

---

## ✨ Features

| Feature | Status |
|---|---|
| Unified **DOTS! Manager** GUI (grid + settings) | ✅ Stable |
| **App Config Isolation** (Separated vs. Combined per app) | ✅ Stable |
| Interactive GUI for App Config Management (with app icons) | ✅ Stable |
| Pre-apply warning popup for config separation | ✅ Stable |
| Rofi grid layout (large tiles, auto-fit columns) | ✅ Stable |
| Per-DOTS configuration isolation (`XDG_CONFIG_HOME`) | ✅ Stable |
| Global configuration protection | ✅ Stable |
| Install DOTS from a local directory (`import`) | ✅ Stable |
| Auto-generate manifest (`adopt`) | ✅ Stable |
| Local backup / restore (tar.gz) | ✅ Stable |
| Terminal fallback when Rofi is unavailable | ✅ Stable |
| Remote DOTS import (URL, archive) | 🚧 Planned |
| DOTS marketplace / registry | 🚧 Planned |

---

## ⚙️ Requirements

- **Arch Linux** (primary target) or Arch-based distributions (CachyOS, EndeavourOS, Manjaro).
- **Hyprland** & **SDDM**
- **Rofi** (Wayland-compatible build)
- **Foot** terminal
- **jq** & **Bash** ≥ 5.0

*Optional but recommended:* `rsync` (for faster DOTS copying).

**Dependencies installed automatically if missing:**
```bash
sudo pacman -S --needed hyprland rofi foot jq
```

---

## 🛠️ Detailed Installation & Setup

### What the installer does:
1. Detects your Linux distribution.
2. Installs missing dependencies via `sudo pacman`.
3. Creates `~/.local/share/DOTS!/` with runtime, registry, logs, and backups.
4. Prepares `_dots-base` (an internal blank session used to launch the selector).
5. Registers an SDDM session entry at `/usr/share/wayland-sessions/dots.desktop`. *(Your actual SDDM config files are never modified).*
6. Creates CLI symlinks in `~/.local/bin/`.

### Post-Installation Path Setup
If `~/.local/bin` is not in your PATH, add this to your `~/.bashrc` or `~/.zshrc`:
```bash
export PATH="$HOME/.local/bin:$PATH"
```

### Keybinding (Optional)
To open the DOTS! Manager from a running DOTS, bind it in your Hyprland config:
```ini
bind = SUPER, D, exec, dots
```

---

## 🎮 Usage

### Graphical Interface (GUI)
The DOTS! Manager features a unified, easy-to-read Rofi UI:
- **Grid Layout:** Auto-fits columns based on how many DOTS you have installed.
- **Pending Banner:** When you click a DOTS, an `⚡ APPLY` banner appears. Click it to log out and switch.
- **App Config Warning:** Before applying, a popup warns you about your App Config Isolation settings, ensuring you know exactly how your apps will behave.

#### Settings Submenu
Click **⚙ Settings** in the grid to access:
| Item | Action |
|---|---|
| 🧱 **App config isolation** | Choose which apps keep separate configs vs. shared configs. |
| 📦 **DOTS management** | Import, Adopt, Backup, Restore, or Remove DOTS. |
| 🩺 **Check (doctor)** | Validate dependencies and system health. |
| 🛡 **Protection policy** | View protected global system paths. |
| 📖 **Command cheat sheet** | Quick help for CLI commands. |
| ⟳ **Reset session state** | Emergency escape hatch to return to the boot selector. |

### Command Line Interface (CLI)
| Command | Description |
|---|---|
| `dots` | Open DOTS! Manager (grid + settings) |
| `dots list` | List installed DOTS |
| `dots import <dir>` | Install DOTS from a local directory |
| `dots adopt <dir>` | Auto-generate `dots.json` for a folder |
| `dots remove <name>` | Remove an installed DOTS |
| `dots launch <name>` | Set the target DOTS (requires logout) |
| `dots backup` | Create a local `.tar.gz` backup |
| `dots restore <file>` | Restore a backup |
| `dots app-isolation` | Open interactive GUI for app config separation |
| `dots apps <name>` | List app config folders for a specific DOTS |
| `dots doctor` | Validate runtime dependencies |

---

## 🧱 App Config Isolation (New in v1.9)

Sometimes you want your `hypr` config to be totally unique per DOTS, but you want your `foot` terminal or `starship` prompt to be **shared** across all your setups. 

DOTS! Manager now supports **App-Level Isolation**:
- **Separated:** The app's config lives strictly inside the DOTS folder (`dots/<Name>/config/<app>`).
- **Combined (Default):** The app's config is symlinked to a shared folder (`shared-config/<app>`), meaning changes apply to all DOTS using that app.

**How to manage it:**
Run `dots app-isolation` to open a beautiful GUI where you can toggle defaults and set per-app overrides using intuitive icons and labels.

---

## 📂 How Configuration Isolation Works

When a DOTS is launched, DOTS! Manager sets the environment variables:
```bash
XDG_CONFIG_HOME=~/.local/share/DOTS!/dots/<Name>/config
XDG_STATE_HOME=~/.local/share/DOTS!/dots/<Name>/state
XDG_CACHE_HOME=~/.local/share/DOTS!/dots/<Name>/cache
```
XDG-aware applications automatically read from the active DOTS directory instead of your default `~/.config`. **Your original `~/.config` is never read, modified, or overwritten.**

---

## 📜 DOTS Manifest (`dots.json`)

Every user DOTS requires a `dots.json` manifest. 

### Minimal Example
```json
{
  "schema": 1,
  "name": "MyDots",
  "version": "1.0.0",
  "description": "My personal Hyprland setup"
}
```

### Full Example (with Environment Overrides)
```json
{
  "schema": 1,
  "name": "MyDots",
  "version": "1.0.0",
  "description": "My personal Hyprland setup",
  "isolation": { "data": false },
  "dependencies": ["hyprland", "waybar", "rofi"],
  "env": {
    "STARSHIP_CONFIG": "{config}/starship/starship.toml",
    "GTK2_RC_FILES": "{config}/gtk-2.0/gtkrc"
  }
}
```

---

## 🛡️ Global Configuration Protection

Global configuration protection is a **core safety feature**. DOTS! Manager actively blocks manifests from modifying critical system files or shared user directories.

**Protected by default:**
- `/etc/sddm.conf`, `/etc/systemd`, `/boot`, `/etc/pacman.conf`, etc.
- `~/.config`, `~/.themes`, `~/.icons`, `~/.local/share/applications`

If a DOTS tries to overwrite a protected path during import, the action is **skipped and logged**, keeping your system safe.

---

## 📁 Directory Layout

```text
~/.local/share/DOTS!/
├── VERSION
├── registry.json
├── settings/
│   └── app-isolation.json     # App isolation rules
├── shared-config/             # Combined app configs
├── state/
├── logs/
├── backups/
├── bin/                       # CLI executables
├── core/                      # Runtime libraries & UI scripts
└── dots/
    ├── _dots-base/            # Internal boot session (hidden)
    └── <YourDots>/            # Your installed setups
        ├── dots.json
        ├── config/
        ├── data/
        └── cache/
```

---

## 🗑️ Uninstallation

Run the installer again:
```bash
./install.sh
```
Select `[4] Uninstall DOTS!`. The interactive uninstaller will ask if you want to preserve your personal DOTS folders and backups. Your `~/.config` and SDDM settings are never touched.

---

## 🩺 Troubleshooting

**`dots: command not found`**
Ensure `~/.local/bin` is in your PATH. Add `export PATH="$HOME/.local/bin:$PATH"` to your shell profile.

**DOTS! session does not appear in SDDM**
Check that `/usr/share/wayland-sessions/dots.desktop` exists. If system permissions blocked it, check `~/.local/share/wayland-sessions/dots.desktop`.

**Switching DOTS has no visible effect**
Hyprland locks `XDG_CONFIG_HOME` at startup. After clicking **⚡ APPLY**, you must log out and log back in for the new environment to take effect.

**Logs**
All operations are logged with UTC timestamps at:
`~/.local/share/DOTS!/logs/dots.log`

---

## 💡 Design Philosophy

| Principle | Description |
|---|---|
| **Simplicity** | No unnecessary frameworks, databases, or background daemons. |
| **Native Tools** | Built purely on Bash, jq, tar, pacman, Rofi, and Foot. |
| **Non-destructive** | Destructive actions always require explicit confirmation. |
| **Protective** | Global system and user configurations are strictly guarded. |
| **Isolated** | Every DOTS owns its environment; apps can be separated or combined. |

---

## 🤝 Contributing

Issues and pull requests are welcome!
1. Open an issue for non-trivial changes.
2. Follow the existing code style (Bash, minimal dependencies).
3. Test on Arch Linux or an Arch-based distribution.

---

## 📄 License

MIT License — see [LICENSE](LICENSE) for details.

Copyright (c) 2026 Khidir (MMKU).

---

<div align="center">

**DOTS! Manager**

*Your Linux. Your DOTS. Your Freedom.*

Made with ❤️ by MMKU.

</div>
