<h1 align="center">UMBRINOC</h1>

<p align="center">
  <b>A one-script Umbriel + Noctalia desktop for Arch Linux</b><br>
  Turns a fresh Arch install into a complete <a href="https://github.com/noctalia-dev/umbriel">Umbriel</a> desktop with the
  <a href="https://github.com/noctalia-dev/noctalia">Noctalia</a> shell and login screen, the CachyOS repos and
  kernel, AMD drivers, fonts and a themed zsh — from the official repos, CachyOS and the AUR, no Flatpak.
</p>

<p align="center">
  <a href="https://github.com/lmaule/arch-umbriel-noctalia/actions/workflows/install-test.yml"><img alt="Install test" src="https://github.com/lmaule/arch-umbriel-noctalia/actions/workflows/install-test.yml/badge.svg"></a>
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-blue"></a>
  <img alt="Arch Linux" src="https://img.shields.io/badge/Arch_Linux-1793D1?logo=archlinux&logoColor=white">
</p>

| In kitty and other modern terminals | On the Linux console (TTY) |
|---|---|
| ![The installer's progress screen in kitty](docs/installer.png) | ![The installer's progress screen on the Linux console](docs/installer-tty.png) |

## Highlights

- **Umbriel + Noctalia**, both by the Noctalia developers: a scrolling-tiling compositor with blur and fluid animations, and the shell on top.
- **Noctalia login screen** (greetd), and your login password unlocks GNOME Keyring.
- **Matching colours everywhere:** GTK, Qt, kitty and Luciole follow Noctalia's theme.
- **CachyOS repos and kernel:** packages built for your CPU, the `linux-cachyos` kernel as the default boot entry
  (Arch's kernel stays as a fallback), and ready-built Umbriel and paru, so the install compiles far less.
- **Fast mirrors and easy updates:** your mirrors are ranked by speed (and kept that way), and a tray icon tells you
  when updates are waiting and installs them in one click.
- **AMD RX 9000 ready:** Mesa/RADV, firmware and 32-bit drivers, detected automatically.
- **Your apps, your choice:** no browser or apps are installed; pick your own browser, Steam, games and VMs
  (multilib is enabled, so Steam installs straight away with `sudo pacman -S steam`).
- **A friendly installer:** questions up front, one password prompt, a progress screen, retry/skip on errors, and a full log.

## Quick start

**You need:** a fresh Arch Linux install (made with [archinstall](https://wiki.archlinux.org/title/Archinstall), which
sets up networking, Bluetooth and power management), a normal user with `sudo`, and an internet connection.

Run as your normal user, not root:

```bash
git clone https://github.com/lmaule/arch-umbriel-noctalia.git
cd arch-umbriel-noctalia
./install-umbrinoc.sh
```

What happens:

1. It shows what it will install and asks its questions (continue, add CachyOS, enable multilib, …).
2. It asks for your **sudo password once** and reuses it for the whole install.
3. A progress screen shows each step as it runs. Everything is logged to `~/umbrinoc-install.log`.
4. If a step fails, you see the end of the log and can **retry**, **skip** or **quit**.
5. A summary lists anything worth checking, then offers to reboot.

After rebooting, choose the **Umbriel** session at the Noctalia login screen.

> **Heads-up:** [Umbriel](https://github.com/noctalia-dev/umbriel) is young. Its own README says configuration keys,
> keybinds and behaviour may change between releases. With the CachyOS repos it's installed ready-built (a recent
> snapshot); without them it's `umbriel-git` from the AUR (built from its latest code). If an update breaks something,
> `umbriel config validate` shows what changed in the config.

### Options

| Flag | What it does |
|---|---|
| `--git` | Use the development (`-git`) packages for Noctalia and the greeter |
| `--no-greeter` | Skip the login screen (start Umbriel from a TTY with `start-umbriel`) |
| `--no-blur` | Leave out the blur settings |
| `--amd-gpu` / `--no-amd-gpu` | Force or skip the AMD driver step (default: detect an AMD card) |
| `--no-cachyos` | Don't add the CachyOS repos, kernel, mirror ranking and update notifier (plain Arch packages; Umbriel is compiled from the AUR) |
| `--yes` | Answer yes to every question, stop on the first error, never reboot |
| `--verbose` | Show the full output instead of the progress screen |

## What it installs

| Area | Packages |
|---|---|
| CachyOS | Their repos (optimised builds for your CPU), `linux-cachyos`, `linux-cachyos-headers`, `cachyos-rate-mirrors`, `cachy-update` (+ `libnotify`) |
| Desktop | Umbriel¹ (with its screen-sharing portal and Xwayland), `noctalia`, `xdg-desktop-portal-gtk`, PipeWire, `polkit`, `upower`, `ddcutil`, `quickshell` |
| Login screen | `greetd`, `noctalia-greeter` |
| AMD GPU | `mesa`, `vulkan-radeon`, `linux-firmware-amdgpu`, 32-bit drivers, `vulkan-tools`, `mesa-utils`, `libva-utils` |
| Terminal & shell | `kitty`, `zsh` (completions, autosuggestions, syntax highlighting), `starship`, `fastfetch` |
| Fonts | `noto-fonts`, `noto-fonts-cjk`, `noto-fonts-emoji`, `ttf-jetbrains-mono-nerd`, Nerd Font symbols |
| Files | `luciole`, `xdg-user-dirs`, `gvfs` (phones, SMB, NFS, network discovery, iPhone, cameras), `avahi`, `nss-mdns`, thumbnail/archive helpers (`ffmpeg`, `ffmpegthumbnailer`, `poppler`, `7zip`), `xdg-terminal-exec` |
| Passwords | `gnome-keyring`, `libsecret`, `seahorse` |
| Theming | `adw-gtk-theme`, `nwg-look`, `qt6ct`, `capitaine-cursors`, `dconf` |

With CachyOS (the default), the CachyOS repos (`[cachyos]` plus the `v3`, `v4` or `znver4` set that suits your CPU) are
added above Arch's, a full update swaps in their optimised builds (including Mesa and pacman), and `linux-cachyos` +
`linux-cachyos-headers` are installed. Umbriel, the Noctalia greeter and `paru` then come ready-built from CachyOS instead of the AUR.
`cachyos-rate-mirrors` ranks Arch's and CachyOS's mirrors by speed straight away (so the rest of the install downloads
from the fastest ones), and `cachy-update` adds the update notifier — see [Updating your system](#updating-your-system).

¹ From the AUR (`umbriel-git`, only without CachyOS).
AUR packages are maintained by the community, not by the app developers. If no AUR helper is installed, `paru` is set up first.
To save time, AUR packages are built without debug info, link-time optimisation or test suites (your own `makepkg.conf` isn't changed).

## What it configures

**Desktop**
- **Umbriel** gets the split config from `config/umbriel/`. An existing `~/.config/umbriel` is backed up first.
  If niri is installed, the installer offers to remove it (your `~/.config/niri` is kept).
- **Noctalia** gets `config/noctalia/config.toml`: its polkit agent (password prompts for apps) and colour templates.
- **Login screen:** greetd runs the Noctalia greeter, and any previous display manager is disabled.
- **Screenshots** are taken by Noctalia, saved to `~/Pictures/Screenshots` and copied to the clipboard.
- **Monitor brightness:** Noctalia's brightness keys and slider also work on external monitors that support DDC/CI (via `ddcutil`).

**Look and feel**
- GTK apps use `adw-gtk3`, Qt apps use qt6ct, with the capitaine cursor theme.
- Noctalia's templates colour GTK, Qt, kitty and Luciole (and btop, if you install it) to match your theme (and your wallpaper, if you theme from it).
- kitty uses JetBrains Mono Nerd Font. zsh becomes your login shell, with the Starship *Pastel Powerline* prompt and fastfetch.

**Everyday details**
- Your login password unlocks GNOME Keyring, and `passwd` keeps the two in sync.
- [Luciole](https://docs.noctalia.dev/luciole/), Noctalia's file manager, opens folders
  and is also the Open/Save dialog in other apps, in Noctalia's colours.
- Luciole's sidebar lists Documents, Downloads, Music, Pictures and Videos, and its "Open Terminal Here" uses kitty.
- Network shares are discoverable, and `.local` hostnames resolve.
- Window rules float Picture-in-Picture video and the Bitwarden extension's pop-out (a small box in the middle of the
  screen), and are ready for Steam if you install it (its small windows float, its pop-ups stay in the corner).

Every system file it edits is backed up first as `<file>.bak.<timestamp>`, and re-running it is safe.

## Keybinds

`Mod` is the Super (Windows) key. Press `Mod+Shift+/` to see every bind on screen.

| Key | Action | | Key | Action |
|---|---|---|---|---|
| `Mod+Return` | Terminal (kitty) | | `Mod+Q` | Close window |
| `Mod+B` | Browser (your default) | | `Mod+T` | Toggle floating |
| `Mod+E` | Files (Luciole) | | `Mod+F` | Maximise column |
| `Mod+Shift+E` | Text editor (Zed, if installed) | | `Mod+O` | Overview |
| `Mod` (tap) or `Mod+Space` | App launcher | | `Mod+1`…`9` | Go to workspace |
| `Mod+S` | Control center | | `Alt+Tab` | Window switcher |
| `Mod+Shift+S` | Noctalia settings | | `Ctrl+Shift+1/2/3` | Screenshot: region / screen / window |
| `Mod+Alt+L` | Lock screen | | `Mod+←→↑↓` | Move focus |
| `Mod+Shift+Q` | Session menu | | | |

<details>
<summary><b>All keybinds</b></summary>

| Key | Action |
|---|---|
| **Apps** | |
| `Mod+Return` | kitty |
| `Mod+B` | Your default browser (once you've installed one) |
| `Mod+E` | Luciole |
| `Mod+Shift+E` | Zed (install it yourself: `sudo pacman -S zed`) |
| **Noctalia** | |
| `Mod` (tap), `Mod+Space` or `Mod+Ctrl+Return` | Launcher |
| `Mod+S` | Control center |
| `Mod+Shift+S` or `Mod+Shift+Comma` | Settings |
| `Mod+Shift+Return` | Wallpaper picker |
| `Mod+Shift+Q` | Session menu (log out, reboot, shut down) |
| `Mod+Alt+L` | Lock screen |
| `Alt+Tab` / `Alt+Shift+Tab` | Window switcher |
| `Ctrl+Shift+1` / `2` / `3` | Screenshot: region / screen / window |
| **Windows** | |
| `Mod+Q` | Close window |
| `Mod+←→↑↓` or `Mod+H/J/K/L` | Move focus |
| `Mod+Ctrl+←→↑↓` or `Mod+Ctrl+H/J/K/L` | Move window or column |
| `Mod+Home` / `Mod+End` | First / last column |
| `Mod+Ctrl+Home` / `Mod+Ctrl+End` | Move column to the start / end |
| `Mod+[` / `Mod+]` | Move window into / out of the column on the left / right |
| `Mod+,` / `Mod+.` | Pull the next window into the column / push this one out |
| `Mod+T` | Toggle floating |
| `Mod+Shift+V` | Switch focus between floating and tiled windows |
| `Mod+F` / `Mod+Shift+F` / `Mod+M` | Maximise column / fullscreen / maximise to screen edges |
| `Mod+P` | Pin (keep on top across workspaces) |
| `Mod+W` | Tabbed column |
| `Mod+C` | Centre column |
| `Mod+R` / `Mod+Shift+R` | Cycle column widths |
| `Mod+Ctrl+Shift+R` / `Mod+Ctrl+R` | Cycle window heights |
| `Mod+-` / `Mod+=` | Column narrower / wider |
| `Mod+Shift+-` / `Mod+Shift+=` | Window shorter / taller |
| `Mod+Ctrl+F` | Fill the screen width |
| `Mod+Shift+Space` / `Mod+Ctrl+Space` | Send window to the scratchpad / show or hide the scratchpad |
| **Workspaces and monitors** | |
| `Mod+1`…`9` | Go to workspace (press again to go back) |
| `Mod+Ctrl+1`…`9` | Move column to workspace |
| `Mod+Tab` | Previous workspace |
| `Mod+O` or the top-left screen corner | Overview |
| `Mod+scroll wheel` | Switch workspace (`+Ctrl` moves the column) |
| `Mod+Shift+←→↑↓` | Focus another monitor (`+Ctrl` moves the column there) |
| **System** | |
| `Mod+Shift+/` or `Mod+Shift+Escape` | Show all keybinds |
| `Mod+Escape` | Get your shortcuts back from a fullscreen app that grabbed them |
| `Mod+Shift+P` / `Mod+Ctrl+P` | Monitors off / on |
| `Ctrl+Alt+Delete` | Quit Umbriel (asks first) |
| Volume, mic, media and brightness keys | Handled by Noctalia, with on-screen display |

</details>

## Customising

Edit the files in `~/.config/umbriel/cfg/`; Umbriel applies them as soon as you save and shows any mistakes on screen
(or run `umbriel config validate`). Noctalia settings changed in its
Settings window are saved separately, in `~/.local/state/noctalia/settings.toml`.

`rules.toml` and `input.toml` also include examples that are commented out because they depend on your machine:
sending Steam and Faugus to a "Gaming" workspace, and mapping a touchscreen to its monitor (find the name with
`umbriel outputs`). Uncomment them and set your own workspace or monitor name. Check a window's app ID with `umbriel windows`.

<details>
<summary><b>Repo layout</b></summary>

The config is split into small files, based on Umbriel's example config and Noctalia's Umbriel guide.

```text
config/                       → copied to ~/.config/
├── umbriel/
│   ├── config.toml           # just includes the files below
│   └── cfg/
│       ├── general.toml      # autostart (Noctalia, update tray icon), workspaces, hot corner
│       ├── environment.toml  # environment variables (Qt theme, Electron)
│       ├── input.toml        # keyboard, touchpad, mouse, cursor, touchscreen example
│       ├── appearance.toml   # borders, rounded corners
│       ├── layout.toml       # scrolling layout, gaps, column widths
│       ├── rules.toml        # window rules (+ Gaming workspace example)
│       ├── blur.toml         # blur (left out with --no-blur)
│       ├── keybinds.toml     # all keybinds
│       └── outputs.toml      # monitor setup (commented example)
├── noctalia/
│   └── config.toml           # polkit agent, colour templates
└── xdg-desktop-portal/
    └── umbriel-portals.conf  # Luciole as the Open/Save file picker
etc/dconf/                    → copied to /etc/dconf/ (GTK theme, cursor defaults)
.github/workflows/            # the install test
install-umbrinoc.sh
```

</details>

## Updating your system

With CachyOS (the default):

- **Update notifier:** `cachy-update` (CachyOS's [Arch-Update](https://github.com/Antiz96/arch-update)) checks for
  updates once a day and shows a notification. Its icon sits in Noctalia's bar tray; click it to update. It opens
  kitty and runs the whole update: Arch news first, then repo and AUR packages (with paru), then help with `.pacnew`
  files, orphaned packages, the package cache and services that need a restart. Run `arch-update` in a terminal to do
  the same, or `arch-update --help` for more.
- **Mirrors:** `cachyos-rate-mirrors` re-ranks Arch's and CachyOS's mirrors by speed about every 10 days (a systemd
  timer). Run `sudo cachyos-rate-mirrors` to do it now; the previous lists are kept as `*-backup` in `/etc/pacman.d/`.
  If you used `reflector`, its timer is turned off so the two don't overwrite each other.

To turn them off: remove the `arch-update --tray` line from `autostart` in `~/.config/umbriel/cfg/general.toml` (tray
icon), `sudo systemctl --global disable arch-update.timer` (daily check), or
`sudo systemctl disable cachyos-rate-mirrors.timer` (mirror ranking).

## Updating the installer

```bash
cd arch-umbriel-noctalia
git pull
./install-umbrinoc.sh
```

Re-running only changes what's different. If the repo's Umbriel or Noctalia config has changed and you've edited
yours, your version is moved to `~/.config/umbriel.bak.<timestamp>` (or `config.toml.bak.<timestamp>`) first, so you can
copy your changes back.

## After installing

- **Check the kernel:** `uname -r` should end in `-cachyos`.
- **Check the GPU:** `vulkaninfo --summary` should list your Radeon card with the RADV driver.
- **Install your apps.** Nothing beyond the desktop is installed, so add what you use, for example:
  - a browser, then make it the default so `Mod+B` opens it:
    `xdg-settings set default-web-browser <name>.desktop` (the names are in `/usr/share/applications`)
  - Steam: `sudo pacman -S steam` (multilib is already on, with the 32-bit AMD drivers)
  - AMD GPU control (fan curves, power limits): `sudo pacman -S lact && sudo systemctl enable --now lactd`
  - AUR apps with `paru -S <name>`
- **More Noctalia commands:** `noctalia msg --help` lists everything you can bind to a key.

## CachyOS kernel and boot entries

The installer finds your bootloader and adds the CachyOS kernel to it:

- **systemd-boot, unified kernel images** (archinstall's UKI option, `EFI/Linux/arch-linux.efi`): your Arch
  kernel's mkinitcpio preset is copied to `/etc/mkinitcpio.d/linux-cachyos.preset` with the names changed, which
  builds `EFI/Linux/arch-linux-cachyos.efi` with the same kernel options (`/etc/kernel/cmdline`). Kernel updates
  rebuild it automatically. `loader.conf` gets `default arch-linux-cachyos.efi`.
- **systemd-boot, entry files:** your Arch entry is copied to `loader/entries/linux-cachyos.conf` (same root,
  microcode and kernel options; only `vmlinuz-linux-cachyos` / `initramfs-linux-cachyos.img` change), and
  `loader.conf` gets `default linux-cachyos.conf`.
- Changed files are backed up first (`loader.conf.bak.<timestamp>`, `linux-cachyos.preset.bak.<timestamp>`).
- **GRUB:** `grub-mkconfig` adds it to the menu. **Limine:** CachyOS's `limine-mkinitcpio-hook` adds it.

Your Arch kernel stays installed and in the boot menu. If the CachyOS kernel doesn't boot, pick **Arch Linux (linux)**
in the boot menu.

**Going back to plain Arch:** make Arch the default again (`default` line in `/boot/loader/loader.conf`), remove the
kernel with `sudo pacman -Rns linux-cachyos linux-cachyos-headers`, and delete `loader/entries/linux-cachyos.conf` or
`EFI/Linux/arch-linux-cachyos.efi`.
To remove the repos too, use CachyOS's own script, which swaps the packages back to Arch's builds:

```bash
curl -O https://mirror.cachyos.org/cachyos-repo.tar.xz && tar xvf cachyos-repo.tar.xz && cd cachyos-repo && sudo ./cachyos-repo.sh --remove
```

## Troubleshooting

| Problem | What to do |
|---|---|
| CachyOS step failed at the full update | Usually a package conflict pacman won't resolve on its own. Run `sudo pacman -Syu` yourself, answer its questions, then re-run the installer. |
| A step failed | Press **r** to retry, or check `~/umbrinoc-install.log`. Run with `--verbose` to watch the output live. |
| AMD step says *skipped* | The start screen says whether an AMD GPU was found. Use `--amd-gpu` to force it. |
| Steam (once installed) says *Couldn't set up Steam data* | Something made `~/.steam/steam` a plain folder instead of a link. Run `mv ~/.steam ~/.steam.old` and start Steam again. |
| Open/Save dialogs in apps don't appear | Luciole is still young. Delete the `FileChooser` line in `~/.config/xdg-desktop-portal/umbriel-portals.conf`, then log out and back in, to use GTK's dialog instead. |
| Saved passwords keep asking to be unlocked | Open *Passwords and Keys* and make sure the **Login** keyring's password matches your login password. |
| Umbriel ignores your config edits | Run `umbriel config validate` to see the error. Your previous config is in `~/.config/umbriel.bak.*`. |

> **About the sudo password:** while the installer runs, it's kept in a file only your user can read, in your
> runtime folder (in memory, not on disk), so build tools like `makepkg` can use it. It's deleted when the
> installer exits. If your user has passwordless sudo, nothing is asked or stored.

## Testing

On every push, and every Monday, a [GitHub test](.github/workflows/install-test.yml) runs the installer in an Arch
Linux container with real packages, validates the Umbriel config with Umbriel, and checks the installed files and packages.
A container can't boot or test the login screen and GPU, so the first install on real hardware is the final check.
It runs with the CachyOS repos and kernel; there's no bootloader in a container, so the boot entry is tested locally
(`local-test` skill, with a fake systemd-boot `/boot`, in both the entry-file and unified-kernel-image layouts).

## Development

The repo includes [Claude Code](https://claude.com/claude-code) skills in `.claude/skills/` for working on it:

| Skill | What it does |
|---|---|
| `add-app` | Checklist for adding, swapping or removing an app: package lists, keybinds, README, CI |
| `verify-arch-package` | Looks up exact package, command and desktop-file names in the official repos and the AUR (`scripts/pkginfo.py`) |
| `local-test` | Runs the installer against stand-in commands, without installing anything (`scripts/run-local-test.sh`) |
| `ci-check` | Waits for the GitHub install test and reports results and timings (`scripts/watch-ci.sh`, `scripts/ci-timings.py`) |
| `readme-screenshots` | Re-takes the installer screenshots above (`scripts/take-screenshots.sh`) |

The scripts also work on their own, without Claude Code.

## Credits

- [Umbriel](https://github.com/noctalia-dev/umbriel) and [Noctalia](https://github.com/noctalia-dev/noctalia) by the
  Noctalia developers. The Umbriel config is based on Umbriel's example config and Noctalia's Umbriel guide.
- The CachyOS repo setup uses [CachyOS](https://cachyos.org)'s own `cachyos-repo` files (keyring, mirror lists, repo
  scripts), downloaded at install time.
- The keybind layout and the dconf defaults come from
  [cachyos/cachyos-niri-noctalia](https://github.com/cachyos/cachyos-niri-noctalia) (GPL-3.0), originally for niri.

## License

[GPL-3.0](LICENSE). Parts are derived from GPL-3.0 work (see Credits), so the whole repo uses the same licence.
