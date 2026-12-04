#!/usr/bin/env bash
# Arch desktop setup: Umbriel + Noctalia shell + Noctalia greeter, plus drivers, apps and shell config.
#
# Usage:  ./install-umbrinoc.sh [options]
#   --git         use the -git (development) packages for noctalia / noctalia-greeter
#   --no-greeter  skip greetd + noctalia-greeter setup
#   --no-blur     leave out the blur settings (cfg/blur.toml)
#   --amd-gpu     force-install AMD GPU drivers (default: auto-detect an AMD card)
#   --no-amd-gpu  skip AMD GPU drivers
#   --no-cachyos  don't add the CachyOS repos, kernel, mirror ranking and update notifier
#   --yes         don't ask questions (answer yes to everything, never reboot)
#   --verbose     show the full output instead of the progress screen
#
# Run as your normal user (NOT root), from a clone of the repo: it installs the
# config files in config/ and etc/ next to it. sudo is used where needed.
# Everything is logged to ~/umbrinoc-install.log.

# No `set -e` here: each step runs in its own subshell with `set -e`, so a
# failing step can be retried or skipped instead of killing the installer.
set -uo pipefail

USE_GIT=0
WITH_GREETER=1
WITH_BLUR=1
AMD_GPU=auto
WITH_CACHYOS=1
ASSUME_YES=0
VERBOSE=0
for arg in "$@"; do
  case "$arg" in
    --git) USE_GIT=1 ;;
    --no-greeter) WITH_GREETER=0 ;;
    --no-blur) WITH_BLUR=0 ;;
    --amd-gpu) AMD_GPU=yes ;;
    --no-amd-gpu) AMD_GPU=no ;;
    --no-cachyos) WITH_CACHYOS=0 ;;
    --yes|-y) ASSUME_YES=1 ;;
    --verbose|-v) VERBOSE=1 ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

# The progress screen needs a real terminal; otherwise print everything.
[[ -t 0 && -t 1 ]] || VERBOSE=1

# ── Colours and symbols ─────────────────────────────────────────────────────
# Three palettes, picked by what the terminal can show:
#   truecolor  kitty and most modern terminals — the pastel design
#   256        terminals without 24-bit colour — nearest 256-colour shades
#   16         the Linux TTY console — basic ANSI colours. It turns every 24-bit
#              pastel into plain white, so those can't be used there.
# The TTY's font also lacks symbols like ✔ ✘ ○ and the braille spinner, so it
# gets plain ones that every console font has.
COLOR_DEPTH=none
if [[ -t 1 && -z ${NO_COLOR:-} ]]; then
  if [[ ${TERM:-} == linux ]]; then
    COLOR_DEPTH=16
  elif [[ ${COLORTERM:-} == truecolor || ${COLORTERM:-} == 24bit \
          || ${TERM:-} =~ (kitty|ghostty|foot|wezterm|alacritty|direct) ]]; then
    COLOR_DEPTH=truecolor
  elif (( $(tput colors 2>/dev/null || echo 8) >= 256 )); then
    COLOR_DEPTH=256
  else
    COLOR_DEPTH=16
  fi
fi

case $COLOR_DEPTH in
  truecolor)
    GRN=$'\e[38;2;166;227;161m' RED=$'\e[38;2;243;139;168m' YLW=$'\e[38;2;249;226;175m'
    ACC=$'\e[38;2;203;166;247m' MUT=$'\e[38;2;127;132;156m' TXT=$'\e[38;2;205;214;244m'
    BAR_OFF=$'\e[38;2;69;71;90m'
    GRAD=( $'\e[38;2;137;180;250m' $'\e[38;2;160;170;250m' $'\e[38;2;180;160;248m'
           $'\e[38;2;203;166;247m' $'\e[38;2;220;160;230m' $'\e[38;2;245;194;231m' ) ;;
  256)
    GRN=$'\e[38;5;151m' RED=$'\e[38;5;211m' YLW=$'\e[38;5;223m'
    ACC=$'\e[38;5;183m' MUT=$'\e[38;5;103m' TXT=$'\e[38;5;189m'
    BAR_OFF=$'\e[38;5;238m'
    GRAD=( $'\e[38;5;111m' $'\e[38;5;147m' $'\e[38;5;141m' $'\e[38;5;183m' $'\e[38;5;182m' $'\e[38;5;218m' ) ;;
  16)
    GRN=$'\e[1;32m' RED=$'\e[1;31m' YLW=$'\e[1;33m'
    ACC=$'\e[1;35m' MUT=$'\e[0;37m' TXT=$'\e[1;37m'
    BAR_OFF=$'\e[1;30m'   # bold black = dark grey on the console
    GRAD=( $'\e[1;36m' $'\e[1;34m' $'\e[1;34m' $'\e[1;35m' $'\e[1;35m' $'\e[0;35m' ) ;;
esac

if [[ $COLOR_DEPTH == none ]]; then
  RST='' BOLD='' DIM='' GRN='' RED='' YLW='' ACC='' MUT='' TXT='' BAR_OFF='' EL=''
  GRAD=( '' '' '' '' '' '' )
else
  RST=$'\e[0m' BOLD=$'\e[1m' EL=$'\e[K'
  # The console shows "dim" as its own odd colour, so only use it elsewhere.
  if [[ $COLOR_DEPTH == 16 ]]; then DIM=''; else DIM=$'\e[2m'; fi
fi

if [[ ${TERM:-} == linux ]]; then
  SYM_OK='√' SYM_FAIL='x' SYM_TODO='·' SYM_SKIP='-' SYM_ARROW='>' SYM_DASH='-' SYM_DOT='*'
  SPIN=('|' '/' '-' '\')
else
  SYM_OK='✔' SYM_FAIL='✘' SYM_TODO='○' SYM_SKIP='–' SYM_ARROW='›' SYM_DASH='—' SYM_DOT='•'
  SPIN=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
fi

LOG="$HOME/umbrinoc-install.log"
WARN_FILE=$(mktemp)

# info/warn are used inside steps, whose output goes to the log. Warnings are
# also collected in WARN_FILE and shown in the summary at the end.
info() { if [[ -t 1 ]]; then printf '\e[1;34m==>\e[0m %s\n' "$*"; else printf '==> %s\n' "$*"; fi; }
warn() {
  if [[ -t 1 ]]; then printf '\e[1;33m==> WARNING:\e[0m %s\n' "$*"; else printf '==> WARNING: %s\n' "$*"; fi
  printf '%s\n' "$*" >> "$WARN_FILE"
}
die() { printf '%s==> ERROR:%s %s\n' "$RED$BOLD" "$RST" "$*" >&2; exit 1; }

# Questions are only asked before the progress screen starts.
confirm() {
  [[ $ASSUME_YES -eq 1 ]] && return 0
  local r; read -rp "$(printf '%s::%s %s %s[y/N]%s ' "$ACC" "$RST" "$1" "$MUT" "$RST")" r
  [[ $r =~ ^[Yy]$ ]]
}

# ── Sanity checks ───────────────────────────────────────────────────────────
[[ $EUID -eq 0 ]] && die "Run this as your normal user, not root (AUR builds refuse root)."
command -v pacman >/dev/null || die "pacman not found — this script is for Arch-based systems."
command -v sudo   >/dev/null || die "sudo is required."

# Config files live next to this script (config/ and etc/ in the repo).
REPO_DIR=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
[[ -d $REPO_DIR/config/umbriel && -d $REPO_DIR/etc/dconf ]] || die \
  "config/ and etc/ not found next to this script. Clone the whole repo and run it from there:
    git clone https://github.com/lmaule/arch-umbriel-noctalia.git && cd arch-umbriel-noctalia && ./install-umbrinoc.sh"

SHELL_PKG=noctalia
GREETER_PKG=noctalia-greeter
if [[ $USE_GIT -eq 1 ]]; then
  SHELL_PKG=noctalia-git
  GREETER_PKG=noctalia-greeter-git
fi

# ═════════════════════════════════════════════════════════════════════════════
#  Helpers used by the steps
# ═════════════════════════════════════════════════════════════════════════════

AUR_HELPER=""
ensure_aur_helper() {
  [[ -n $AUR_HELPER ]] && return 0
  local h tmp
  for h in paru yay; do
    if command -v "$h" >/dev/null; then AUR_HELPER=$h; return 0; fi
  done
  if pacman -Si paru &>/dev/null; then
    info "No AUR helper found — installing paru from the repos"
    sudo pacman -S --needed --noconfirm paru
    AUR_HELPER=paru; return 0
  fi
  info "No AUR helper found — installing paru-bin"
  tmp=$(mktemp -d)
  git clone --depth 1 https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"
  (cd "$tmp/paru-bin" && makepkg -si --noconfirm)
  rm -rf "$tmp"
  AUR_HELPER=paru
}

# Install from official repos if available, otherwise from the AUR.
install_pkg() {
  local pkg=$1
  if pacman -Qq "$pkg" &>/dev/null; then
    info "$pkg already installed"
  elif pacman -Si "$pkg" &>/dev/null; then
    info "Installing $pkg from official repos"
    sudo pacman -S --needed --noconfirm "$pkg"
  else
    ensure_aur_helper
    info "Installing $pkg from the AUR via $AUR_HELPER"
    "$AUR_HELPER" -S --needed --noconfirm "$pkg"
  fi
}

# install_one_of "Label" pkg1 pkg2 ...
# Installs the first candidate found (official repos first, then the AUR).
# For optional apps: returns 1 with a warning (never aborts) if it fails.
install_one_of() {
  local label=$1 p; shift
  for p in "$@"; do
    if pacman -Qq "$p" &>/dev/null; then info "$label already installed ($p)"; return 0; fi
  done
  for p in "$@"; do
    if pacman -Si "$p" &>/dev/null; then
      info "Installing $label ($p from official repos)"
      if sudo pacman -S --needed --noconfirm "$p"; then return 0; fi
      warn "$label ($p) failed to install — skipped. See the log for details."
      return 1
    fi
  done
  ensure_aur_helper
  for p in "$@"; do
    if "$AUR_HELPER" -Si "$p" &>/dev/null; then
      info "Installing $label ($p from the AUR)"
      if "$AUR_HELPER" -S --needed --noconfirm "$p"; then return 0; fi
      warn "$label ($p) failed to install — skipped. See the log for details."
      return 1
    fi
  done
  warn "Couldn't find a package for $label (tried: $*) — skipped."
  return 1
}

PACMAN_CONF=/etc/pacman.conf
BOOT_DIR=/boot
MKINITCPIO_D=/etc/mkinitcpio.d
multilib_enabled() { grep -qsE '^\s*\[multilib\]' "$PACMAN_CONF"; }

# Enable the [multilib] repo (32-bit libraries for Steam/Proton/Wine), if you
# said yes to it at the start.
WANT_MULTILIB=0
ensure_multilib() {
  multilib_enabled && return 0
  if [[ $WANT_MULTILIB -eq 1 ]]; then
    info "Enabling the [multilib] repo"
    sudo cp "$PACMAN_CONF" "$PACMAN_CONF.bak.$(date +%s)"
    if grep -qE '^#\s*\[multilib\]' "$PACMAN_CONF"; then
      # Normal Arch: uncomment the existing block.
      sudo sed -i '/^#\s*\[multilib\]/,/^#\s*Include/ s/^#\s*//' "$PACMAN_CONF"
    else
      # Some setups (e.g. minimal/container pacman.conf) have no block at all.
      printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | sudo tee -a "$PACMAN_CONF" >/dev/null
    fi
    sudo pacman -Sy
  fi
  multilib_enabled
}

# ── CachyOS ─────────────────────────────────────────────────────────────────
# CachyOS's repos hold x86-64-v3/v4/Zen 4 builds of most Arch packages, their
# kernel, and ready-built AUR favourites (Umbriel, paru, ...). Their
# own cachyos-repo.sh asks questions, so the steps it takes are done here
# without prompts, using the files from their setup archive.
CACHY_MIRROR=https://mirror.cachyos.org
CACHY_KEY=F3B607488DB35A47
cachyos_enabled() { grep -qsE '^\s*\[cachyos\]' "$PACMAN_CONF"; }

# CachyOS's pacman runs install hooks (initramfs, system users, ...) with the
# network cut off, and refuses to run them if it can't. Containers often
# can't; then use pacman's own override, or the kernel never reaches /boot.
cachyos_sandbox_check() {
  if ! sudo unshare --net true &>/dev/null && ! grep -qE '^\s*DisableSandboxNetwork' "$PACMAN_CONF"; then
    info "This system can't cut pacman's hooks off from the network (a container?) — setting DisableSandboxNetwork"
    sudo sed -i '/^\[options\]/a DisableSandboxNetwork' "$PACMAN_CONF"
  fi
}

# CPU level, as glibc reports it ("x86-64-v3 (supported, searched)").
cpu_supports() {
  local ld
  for ld in /lib/ld-linux-x86-64.so.2 /lib64/ld-linux-x86-64.so.2 /usr/lib/ld-linux-x86-64.so.2; do
    [[ -x $ld ]] && { "$ld" --help 2>/dev/null | grep -q "$1 (supported, searched)"; return; }
  done
  return 1
}

# Which CachyOS repo set suits this CPU: znver4 (Zen 4/5), v4 or v3.
cachyos_level() {
  if gcc -march=native -Q --help=target 2>/dev/null | grep -E '^\s*-march=' | grep -qE 'znver[45]'; then echo znver4
  elif cpu_supports x86-64-v4; then echo v4
  else echo v3; fi
}

# A systemd-boot entry for linux-cachyos, made from your Arch entry (stdin):
# same root, microcode and kernel options; only the kernel files change.
cachyos_entry_from() {
  echo "# Added by the UMBRINOC installer (copied from your Arch entry)"
  sed -E -e '/^\s*#/d' \
         -e 's#^(\s*title\s+).*#\1Arch Linux (linux-cachyos)#' \
         -e 's#(/vmlinuz-)linux\s*$#\1linux-cachyos#' \
         -e 's#(/initramfs-)linux(-fallback)?\.img#\1linux-cachyos\2.img#'
}

# Arch's mkinitcpio preset, rewritten for linux-cachyos (stdin -> stdout):
# same build settings, only the kernel, initramfs and UKI file names change.
cachyos_preset_from() {
  sed -E -e 's#vmlinuz-linux([" ]|$)#vmlinuz-linux-cachyos\1#g' \
         -e 's#arch-linux(-fallback)?\.efi#arch-linux-cachyos\1.efi#g' \
         -e 's#initramfs-linux(-fallback)?\.img#initramfs-linux-cachyos\1.img#g'
}

# Unified kernel images (archinstall's UKI option): the Arch kernel boots from
# EFI/Linux/arch-linux.efi, built by mkinitcpio from linux.preset, and
# systemd-boot finds it on its own. Build linux-cachyos the same way. Prints
# the new image's boot-entry id (its file name); returns 1 if it can't.
sdboot_uki_cachyos() {
  local arch="$MKINITCPIO_D/linux.preset" cachy="$MKINITCPIO_D/linux-cachyos.preset"
  local uki arch_uki tmp
  arch_uki=$(sed -nE 's/^\s*default_uki="?([^"]+)"?.*/\1/p' "$arch" | head -1)
  uki=$(sed -nE 's/^\s*default_uki="?([^"]+)"?.*/\1/p' "$cachy" 2>/dev/null | head -1)
  if [[ -z $uki || $uki == "$arch_uki" ]]; then
    info "Your Arch kernel boots as a unified kernel image; building one for linux-cachyos the same way" >&2
    tmp=$(mktemp)
    cachyos_preset_from < "$arch" > "$tmp"
    uki=$(sed -nE 's/^\s*default_uki="?([^"]+)"?.*/\1/p' "$tmp" | head -1)
    if [[ -z $uki || $uki == "$arch_uki" || $uki != *cachyos* ]]; then
      rm -f "$tmp"
      warn "Couldn't work out a separate image name for linux-cachyos from $arch (default_uki=$arch_uki) — no boot entry made." >&2
      return 1
    fi
    if [[ -f $cachy ]]; then sudo cp "$cachy" "$cachy.bak.$(date +%s)"; fi
    sudo install -m 644 "$tmp" "$cachy"
    rm -f "$tmp"
    sed 's/^/   /' "$cachy" >&2
    sudo mkinitcpio -p linux-cachyos >&2
  fi
  if ! sudo test -f "$uki"; then
    warn "mkinitcpio didn't create $uki — no boot entry for linux-cachyos. Check 'sudo mkinitcpio -p linux-cachyos'." >&2
    return 1
  fi
  basename "$uki"
}

# Classic entries: copy your Arch entry to linux-cachyos.conf. Prints the id.
sdboot_conf_cachyos() {
  local boot=$1 dir="$1/loader/entries" new="$1/loader/entries/linux-cachyos.conf" src="" f tmp
  if sudo test -f "$new"; then
    info "systemd-boot entry already there: $new" >&2
  else
    while IFS= read -r f; do
      if sudo grep -qE '^\s*linux\s+/(.*/)?vmlinuz-linux\s*$' "$f" \
         && ! sudo grep -q 'initramfs-linux-fallback' "$f"; then src=$f; break; fi
    done < <(sudo find "$dir" -maxdepth 1 -name '*.conf' 2>/dev/null | sort)
    if [[ -z $src ]]; then
      warn "No systemd-boot entry or unified kernel image for the Arch kernel found, so none was made for linux-cachyos. Add $new with 'linux /vmlinuz-linux-cachyos' and 'initrd /initramfs-linux-cachyos.img' (see README)." >&2
      return 1
    fi
    info "Adding a systemd-boot entry for linux-cachyos (copied from $(basename "$src"))" >&2
    tmp=$(mktemp)
    sudo cat "$src" | cachyos_entry_from > "$tmp"
    grep -q 'vmlinuz-linux-cachyos' "$tmp" || { warn "Couldn't adapt $src for linux-cachyos — no entry made." >&2; rm -f "$tmp"; return 1; }
    sed 's/^/   /' "$tmp" >&2
    sudo install -m 644 "$tmp" "$new"
    rm -f "$tmp"
  fi
  if ! sudo test -f "$boot/vmlinuz-linux-cachyos"; then
    warn "vmlinuz-linux-cachyos isn't in $boot, where your boot entries are. If kernels live elsewhere on your system, copy it there (or fix the entry) before rebooting." >&2
  fi
  echo linux-cachyos.conf
}

# systemd-boot: add a linux-cachyos entry the way your Arch kernel boots (a
# unified kernel image, or an entry file), then make it the default in
# loader.conf (backed up first). The Arch entry stays as a fallback.
sdboot_add_cachyos() {
  local boot esp id f
  boot=$(sudo bootctl --print-boot-path)   # where entries and kernels live
  esp=$(sudo bootctl --print-esp-path)     # where loader.conf lives
  if grep -qsE '^\s*default_uki=' "$MKINITCPIO_D/linux.preset"; then
    id=$(sdboot_uki_cachyos) || return 0
  else
    id=$(sdboot_conf_cachyos "$boot") || return 0
  fi

  f="$esp/loader/loader.conf"
  if sudo grep -qE "^\s*default\s+${id//./\\.}\s*$" "$f" 2>/dev/null; then
    info "linux-cachyos ($id) is already the default boot entry"
  else
    info "Making linux-cachyos ($id) the default boot entry"
    if sudo test -f "$f"; then sudo cp "$f" "$f.bak.$(date +%s)"; fi
    if sudo grep -qE '^\s*default\s' "$f" 2>/dev/null; then
      sudo sed -i -E "s/^\s*default\s.*/default $id/" "$f"
    else
      echo "default $id" | sudo tee -a "$f" >/dev/null
    fi
  fi
  # A default picked in the boot menu (the "d" key) is stored in an EFI
  # variable and beats loader.conf; clear it so the line above counts.
  if [[ -d /sys/firmware/efi/efivars ]]; then sudo bootctl set-default "" &>/dev/null || true; fi
}

# Rank the mirrors now. Failing to rank (offline, mirror status site down)
# only warns: the existing mirror lists stay as they are.
cachyos_rate_mirrors() {
  if systemctl is-enabled reflector.timer &>/dev/null; then
    info "Turning off reflector.timer (cachyos-rate-mirrors ranks the mirrors now)"
    sudo systemctl disable --now reflector.timer || true
  fi
  info "Ranking Arch and CachyOS mirrors by speed (takes up to a minute)"
  if sudo cachyos-rate-mirrors; then
    { sed -n 's/^Server = //p' /etc/pacman.d/mirrorlist | head -3 | sed 's/^/   fastest: /'; } 2>/dev/null || true
    sudo pacman -Syy
  else
    warn "Couldn't rank the mirrors (cachyos-rate-mirrors failed) — your mirror lists are unchanged. Run 'sudo cachyos-rate-mirrors' later."
  fi
}

# Add boot entries for the new kernel with whichever bootloader you use.
cachyos_bootloader() {
  if command -v bootctl >/dev/null && sudo bootctl is-installed &>/dev/null; then
    sdboot_add_cachyos
  elif command -v grub-mkconfig >/dev/null && sudo test -f /boot/grub/grub.cfg; then
    info "Updating GRUB's menu"
    sudo grub-mkconfig -o /boot/grub/grub.cfg
    warn "GRUB: linux-cachyos is in the boot menu (under Advanced options); GRUB's default may still be the Arch kernel."
  elif pacman -Qq limine &>/dev/null; then
    info "Limine: adding boot entries with limine-mkinitcpio-hook"
    if sudo pacman -S --needed --noconfirm limine-mkinitcpio-hook && command -v limine-update >/dev/null; then
      sudo limine-update || warn "limine-update failed — check your Limine entries before rebooting."
    else
      warn "Couldn't set up limine-mkinitcpio-hook — add a Limine entry for linux-cachyos yourself."
    fi
  else
    warn "No systemd-boot, GRUB or Limine found — add a boot entry for linux-cachyos (/boot/vmlinuz-linux-cachyos, /boot/initramfs-linux-cachyos.img) yourself."
  fi
}

# AMD/ATI graphics = PCI vendor 0x1002 with a display class (0x03xxxx). Read
# from the PCI bus, not /sys/class/drm: on a fresh install amdgpu often can't
# load yet (its firmware isn't installed), so the card only shows up on PCI.
has_amd_gpu() {
  local d
  for d in /sys/bus/pci/devices/*; do
    [[ -r $d/vendor && -r $d/class ]] || continue
    if [[ $(<"$d/vendor") == 0x1002 && $(<"$d/class") == 0x03* ]]; then return 0; fi
  done
  return 1
}

# Graphics devices on the PCI bus, for the log.
list_gpus() {
  local d drv found=0
  for d in /sys/bus/pci/devices/*; do
    [[ -r $d/class && $(<"$d/class") == 0x03* ]] || continue
    found=1
    drv=none
    if [[ -e $d/driver ]]; then drv=$(basename "$(readlink -f "$d/driver")"); fi
    printf '  %s vendor=%s device=%s driver=%s\n' "${d##*/}" "$(<"$d/vendor")" "$(<"$d/device")" "$drv"
  done
  [[ $found -eq 1 ]] || echo "  (none found)"
}

# Enable a systemd service; start it now too if systemd is running (it isn't
# in a container or chroot, where `--now` would fail).
svc_enable() {
  if [[ -d /run/systemd/system ]]; then sudo systemctl enable --now "$@"
  else sudo systemctl enable "$@"; fi
}

# version_ge A B  ->  true if A >= B
version_ge() { printf '%s\n%s\n' "$2" "$1" | sort -V -C; }

# Add a pam_gnome_keyring line after the last line of the given type
# (auth/session/password) in a PAM file, unless it's already there.
pam_add() {
  local file=$1 type=$2 line=$3 tmp
  [[ -f $file ]] || return 0
  grep -qE "^\s*${type}\s+.*pam_gnome_keyring\.so" "$file" && return 0
  tmp=$(mktemp)
  awk -v t="$type" -v l="$line" '
    { lines[NR] = $0; if ($1 == t) last = NR }
    END {
      for (i = 1; i <= NR; i++) { print lines[i]; if (i == last) print l }
      if (!last) print l
    }
  ' "$file" > "$tmp"
  sudo install -m 644 "$tmp" "$file"
  rm -f "$tmp"
}

# Copies config/<app> to ~/.config/<app>. If you already have a different
# config there, it's moved to ~/.config/<app>.bak.<timestamp> first.
install_config() {
  local src=$1 dest=$2 bak
  if [[ -e $dest ]] && diff -rq "$src" "$dest" &>/dev/null; then
    info "$dest is already up to date"
    return 0
  fi
  if [[ -e $dest ]]; then
    bak="$dest.bak.$(date +%Y%m%d-%H%M%S)"
    warn "Your previous $dest was moved to $bak"
    mv "$dest" "$bak"
  fi
  info "Installing $dest"
  mkdir -p "$(dirname "$dest")"
  cp -r "$src" "$dest"
}

# ═════════════════════════════════════════════════════════════════════════════
#  Package lists from the official repos. step_packages installs them all in
#  one pacman run (so post-install hooks run once); each step still installs
#  its own list with --needed, which is a no-op after that, or the fallback if
#  the one-go install failed.
# ═════════════════════════════════════════════════════════════════════════════

PKGS_DESKTOP=(xdg-desktop-portal-gtk kitty fastfetch hwdata
              pipewire wireplumber pipewire-pulse polkit upower ddcutil
              quickshell)   # quickshell: QtQuick toolkit for custom widgets and Quickshell-based shells
PKGS_ZSH=(zsh zsh-completions zsh-autosuggestions zsh-syntax-highlighting starship)
#   noto-fonts:              main UI font, wide language coverage
#   noto-fonts-cjk:          Chinese / Japanese / Korean
#   noto-fonts-emoji:        colour emoji (Noctalia's launcher has an emoji picker)
#   ttf-jetbrains-mono-nerd: coding font with Nerd Font icons, used for kitty
#   ttf-nerd-fonts-symbols:  icon fallback so any font can show Nerd Font glyphs
PKGS_FONTS=(noto-fonts noto-fonts-cjk noto-fonts-emoji
            ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols ttf-nerd-fonts-symbols-mono)
# Luciole (the file manager) is built from the AUR in step_files. These are
# GVfs (Trash, phones, network shares) and Luciole's optional helpers: video and
# PDF thumbnails, 7z archives, network TLS and terminal actions.
PKGS_FILES=(xdg-user-dirs xdg-utils
            gvfs gvfs-mtp gvfs-smb gvfs-nfs gvfs-dnssd avahi nss-mdns
            ffmpeg poppler 7zip glib-networking xdg-terminal-exec)
# Optional extras, only installed if your repos have them:
#   gvfs-wsdd: find Windows (SMB) machines   gvfs-afc: iPhone/iPad files
#   gvfs-gphoto2: cameras (PTP)              ffmpegthumbnailer: video thumbnails
PKGS_FILES_OPTIONAL=(gvfs-wsdd gvfs-afc gvfs-gphoto2 ffmpegthumbnailer)
PKGS_KEYRING=(gnome-keyring libsecret seahorse)
PKGS_THEMING=(adw-gtk-theme nwg-look qt6ct capitaine-cursors dconf)

# AMD driver packages -> AMD_PKGS (needs multilib already decided).
amd_packages() {
  local fw_pkg=linux-firmware
  # Newer Arch splits AMD firmware into linux-firmware-amdgpu.
  if pacman -Si linux-firmware-amdgpu &>/dev/null; then fw_pkg=linux-firmware-amdgpu; fi
  AMD_PKGS=("$fw_pkg" mesa vulkan-radeon vulkan-icd-loader libva-utils vulkan-tools mesa-utils)
  if multilib_enabled; then
    AMD_PKGS+=(lib32-mesa lib32-vulkan-radeon lib32-vulkan-icd-loader)
  fi
}

# ═════════════════════════════════════════════════════════════════════════════
#  Steps — each runs in its own subshell with `set -e`; output goes to the log
# ═════════════════════════════════════════════════════════════════════════════

step_update() {
  info "Updating system and installing base tools"
  sudo pacman -Syu --needed --noconfirm base-devel git
}

# CachyOS repos (optimised builds for your CPU), mirror ranking, the update
# notifier and the CachyOS kernel. Runs
# before the big package install, so everything after uses CachyOS's builds.
step_cachyos() {
  local tmp d level awkf mirror_url url
  local -a pkgs=()
  if cachyos_enabled; then
    info "The CachyOS repos are already in $PACMAN_CONF"
    cachyos_sandbox_check
  else
    level=$(cachyos_level)
    info "Adding the CachyOS repos ($level builds for this CPU)"
    tmp=$(mktemp -d)
    curl -fsSL --retry 3 -o "$tmp/cachyos-repo.tar.xz" "$CACHY_MIRROR/cachyos-repo.tar.xz"
    tar -xf "$tmp/cachyos-repo.tar.xz" -C "$tmp"
    d="$tmp/cachyos-repo"

    # Their signing key, then the keyring, mirror lists and CachyOS's pacman
    # (it understands "Architecture = auto") — the exact files their script names.
    # Signing someone's key needs pacman's own local key, which a keyring set
    # up without "pacman-key --init" (e.g. Docker images) doesn't have yet.
    if ! sudo gpg --homedir /etc/pacman.d/gnupg --list-secret-keys 2>/dev/null | grep -q '^sec'; then
      info "Setting up pacman's local signing key"
      sudo pacman-key --init
    fi
    sudo pacman-key --recv-keys "$CACHY_KEY" --keyserver keyserver.ubuntu.com \
      || sudo pacman-key --recv-keys "$CACHY_KEY" --keyserver hkps://keyserver.ubuntu.com:443
    sudo pacman-key --lsign-key "$CACHY_KEY"
    mirror_url=$(sed -nE 's/.*local mirror_url="([^"]+)".*/\1/p' "$d/cachyos-repo.sh" | head -1)
    while IFS= read -r url; do pkgs+=("$mirror_url/$url"); done \
      < <(grep -oE '\$\{mirror_url\}/[^" ]+\.pkg\.tar\.zst' "$d/cachyos-repo.sh" | sed 's#^${mirror_url}/##')
    [[ -n $mirror_url && ${#pkgs[@]} -ge 3 ]] || { echo "Couldn't read the package list from CachyOS's cachyos-repo.sh"; exit 1; }
    sudo pacman -U --needed --noconfirm "${pkgs[@]}"
    cachyos_sandbox_check

    # Their awk script puts the repos above Arch's in pacman.conf.
    case $level in
      znver4) awkf=install-znver4-repo.awk ;;
      v4)     awkf=install-v4-repo.awk ;;
      *)      awkf=install-repo.awk ;;
    esac
    awk -f "$d/$awkf" "$PACMAN_CONF" > "$tmp/pacman.conf" || true
    grep -qE '^\[cachyos\]' "$tmp/pacman.conf" || { echo "CachyOS's $awkf didn't add the repos"; exit 1; }
    sudo cp "$PACMAN_CONF" "$PACMAN_CONF.bak.$(date +%s)"
    sudo install -m 644 "$tmp/pacman.conf" "$PACMAN_CONF"
    rm -rf "$tmp"
    grep -E '^\[cachyos' "$PACMAN_CONF" | sed 's/^/   /'
  fi

  # cachyos-rate-mirrors: ranks Arch's and CachyOS's mirrors by speed from
  # where you are, and re-ranks them every ~10 days (its own timer). Installed
  # with the full update (no partial upgrade), then run once so the kernel and
  # every later download use the fastest mirrors.
  info "Switching to CachyOS's builds (full system update) and adding cachyos-rate-mirrors"
  sudo pacman -Syu --needed --noconfirm cachyos-rate-mirrors
  cachyos_rate_mirrors

  # cachy-update (CachyOS's Arch-Update): a daily update check with a desktop
  # notification, and a tray icon (started from Umbriel's autostart, see
  # config/umbriel/cfg/general.toml) that runs the update in a terminal.
  info "Installing cachy-update (update notifier and tray icon)"
  sudo pacman -S --needed --noconfirm cachy-update libnotify
  sudo systemctl --global enable arch-update.timer

  info "Installing the CachyOS kernel (linux-cachyos); your Arch kernel stays as a fallback"
  sudo pacman -S --needed --noconfirm linux-cachyos linux-cachyos-headers
  # sudo: /boot is often readable by root only.
  if ! sudo test -f "$BOOT_DIR/vmlinuz-linux-cachyos"; then
    warn "The CachyOS kernel isn't in $BOOT_DIR (its install hook didn't run?). Run 'sudo pacman -S linux-cachyos' and check the output before rebooting."
  fi
  cachyos_bootloader
}

# Every official-repo package in one pacman run. Never fails the install: if
# this run fails, each later step installs its own packages as before.
step_packages() {
  local -a all=()
  local p
  ensure_multilib || true   # 32-bit drivers (and Steam, if you install it) need it

  all+=("${PKGS_DESKTOP[@]}" "${PKGS_ZSH[@]}" "${PKGS_FONTS[@]}" "${PKGS_FILES[@]}"
        "${PKGS_KEYRING[@]}" "${PKGS_THEMING[@]}")
  for p in "${PKGS_FILES_OPTIONAL[@]}" "$SHELL_PKG"; do
    if pacman -Si "$p" &>/dev/null; then all+=("$p"); fi
  done
  if [[ $AMD_GPU == yes ]]; then
    amd_packages
    all+=("${AMD_PKGS[@]}")
  fi
  if [[ $WITH_GREETER -eq 1 ]]; then
    all+=(greetd)
    if pacman -Si "$GREETER_PKG" &>/dev/null; then all+=("$GREETER_PKG"); fi
  fi

  info "Installing ${#all[@]} packages from the repos in one go"
  if ! sudo pacman -S --needed --noconfirm "${all[@]}"; then
    info "The one-go install didn't work; each step will install its own packages instead."
  fi
  return 0
}

step_aur() {
  ensure_aur_helper
  info "Using AUR helper: $AUR_HELPER"
}

# AMD GPU drivers (RX 9000 / RDNA 4, e.g. RX 9070 XT)
step_amd() {
  local kver mesa_ver p
  info "Installing AMD GPU drivers (amdgpu kernel driver + Mesa RADV/radeonsi)"

  # Kernel: RDNA 4 needs 6.13+, 6.14+ recommended.
  kver=$(uname -r | grep -oE '^[0-9]+\.[0-9]+')
  if ! version_ge "$kver" 6.13; then
    warn "Kernel $kver is too old for RX 9000 cards (need 6.13+). Update with 'sudo pacman -Syu' and reboot."
  fi

  # 32-bit drivers (Steam, Wine/Proton) need the multilib repo.
  ensure_multilib || true

  amd_packages
  sudo pacman -S --needed --noconfirm "${AMD_PKGS[@]}"

  # AMDVLK is discontinued and can override RADV — remove it if you said yes.
  for p in amdvlk lib32-amdvlk; do
    if pacman -Qq "$p" &>/dev/null; then
      if [[ $REMOVE_AMDVLK -eq 1 ]]; then
        sudo pacman -Rns --noconfirm "$p"
      else
        warn "$p is still installed (discontinued AMD Vulkan driver; RADV is better)."
      fi
    fi
  done

  mesa_ver=$(pacman -Q mesa | awk '{print $2}' | sed -E 's/^[0-9]+://; s/-.*//')
  if ! version_ge "$mesa_ver" 25.0; then
    warn "Mesa $mesa_ver is too old for RX 9000 cards (need 25.0+). Update your system."
  fi
  info "AMD drivers installed (kernel $kver, Mesa $mesa_ver)."
}

step_desktop() {
  local p
  # niri is replaced by Umbriel; remove it if you said yes at the start.
  for p in niri xwayland-satellite; do
    if pacman -Qq "$p" &>/dev/null && [[ $REMOVE_NIRI -eq 1 ]]; then
      info "Removing $p (replaced by Umbriel)"
      sudo pacman -Rns --noconfirm "$p"
    fi
  done

  # Umbriel: CachyOS ships it ready-built as "umbriel" (a recent snapshot);
  # otherwise umbriel-git from the AUR, built from its latest code. An existing
  # umbriel-git is kept. It pulls in its screen-sharing portal and Xwayland.
  if pacman -Qq umbriel-git &>/dev/null || ! cachyos_enabled || ! pacman -Si umbriel &>/dev/null; then
    info "Installing Umbriel (umbriel-git from the AUR; this build takes a few minutes)"
    install_pkg umbriel-git
  else
    info "Installing Umbriel (ready-built from the CachyOS repo)"
    install_pkg umbriel
  fi
  info "Installing desktop companion packages"
  sudo pacman -S --needed --noconfirm "${PKGS_DESKTOP[@]}"

  # ddcutil: brightness control for external monitors over DDC/CI (Noctalia's
  # brightness keys and slider; switched on in config/noctalia/config.toml).
  # The package loads the i2c-dev module at boot and gives the logged-in user
  # access; load it now too so it works before the next reboot.
  if [[ -d /run/systemd/system ]]; then
    sudo modprobe i2c-dev || warn "Couldn't load the i2c-dev module now; it loads at the next boot."
  fi
}

step_zsh() {
  local starship_cfg
  info "Installing zsh"
  sudo pacman -S --needed --noconfirm "${PKGS_ZSH[@]}"

  # Starter ~/.zshrc (skipped if you already have one). Without it, zsh opens a
  # first-run setup wizard the first time you start it.
  if [[ ! -f $HOME/.zshrc ]]; then
    info "Creating a starter ~/.zshrc"
    cat > "$HOME/.zshrc" <<'EOF'
# ~/.zshrc — created by install-umbrinoc.sh

# History
HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt SHARE_HISTORY HIST_IGNORE_ALL_DUPS HIST_IGNORE_SPACE

# Behaviour
setopt AUTO_CD INTERACTIVE_COMMENTS
bindkey -e                                   # emacs-style keys (Ctrl+A, Ctrl+E, ...)
bindkey '^[[H' beginning-of-line             # Home
bindkey '^[[F' end-of-line                   # End
bindkey '^[[3~' delete-char                  # Delete
bindkey '^[[1;5C' forward-word               # Ctrl+Right
bindkey '^[[1;5D' backward-word              # Ctrl+Left

# Tab completion (menu, case-insensitive)
autoload -Uz compinit && compinit
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'

# Aliases
alias ls='ls --color=auto'
alias ll='ls -lah'
alias grep='grep --color=auto'

# Plugins (syntax highlighting must be sourced last)
source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
EOF
  fi

  # Starship prompt + fastfetch on every new terminal. Appended separately so they
  # are also added to an existing ~/.zshrc (each only once).
  if ! grep -qF 'starship init zsh' "$HOME/.zshrc"; then
    info "Enabling the Starship prompt in ~/.zshrc"
    printf '\n# Starship prompt (config: ~/.config/starship.toml)\neval "$(starship init zsh)"\n' >> "$HOME/.zshrc"
  fi
  if ! grep -qE '^[^#]*fastfetch' "$HOME/.zshrc"; then
    info "Showing fastfetch when a terminal opens"
    printf '\n# System info when a terminal opens (interactive shells only)\n[[ -o interactive ]] && command -v fastfetch >/dev/null && fastfetch\n' >> "$HOME/.zshrc"
  fi

  # Starship theme: the Pastel Powerline preset (needs a Nerd Font — kitty uses
  # JetBrainsMono Nerd Font, set up in the fonts step). Skipped if you have a config.
  starship_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/starship.toml"
  if [[ ! -f $starship_cfg ]]; then
    info "Applying the Starship 'Pastel Powerline' preset ($starship_cfg)"
    mkdir -p "$(dirname "$starship_cfg")"
    starship preset pastel-powerline -o "$starship_cfg"
  else
    info "$starship_cfg already exists — leaving your Starship config alone"
  fi

  # Make zsh your login shell (takes effect next time you log in).
  if [[ $(getent passwd "$USER" | cut -d: -f7) != /usr/bin/zsh ]]; then
    info "Setting zsh as the default shell for $USER"
    sudo chsh -s /usr/bin/zsh "$USER"
  fi
}

step_fonts() {
  local kitty_cfg
  info "Installing fonts"
  sudo pacman -S --needed --noconfirm "${PKGS_FONTS[@]}"
  fc-cache -f

  # Use JetBrains Mono Nerd Font in kitty, unless you've already picked a font.
  kitty_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/kitty/kitty.conf"
  if ! grep -qsE '^\s*font_family\s' "$kitty_cfg"; then
    info "Setting kitty's font to JetBrainsMono Nerd Font ($kitty_cfg)"
    mkdir -p "$(dirname "$kitty_cfg")"
    printf '\n# Added by install-umbrinoc.sh\nfont_family JetBrainsMono Nerd Font\nfont_size 11.0\n' >> "$kitty_cfg"
  fi
}

# File manager (Luciole), user dirs, MTP & network shares
step_files() {
  local p terminals
  if pacman -Qq nautilus &>/dev/null && [[ $REMOVE_NAUTILUS -eq 1 ]]; then
    info "Removing Nautilus (replaced by Luciole)"
    sudo pacman -Rns --noconfirm nautilus \
      || warn "Couldn't remove Nautilus (another package may need it); it's left installed."
  fi

  info "Installing XDG user dirs, MTP and network share support"
  sudo pacman -S --needed --noconfirm "${PKGS_FILES[@]}"
  # Optional extras (see PKGS_FILES_OPTIONAL), only if your repos have them.
  for p in "${PKGS_FILES_OPTIONAL[@]}"; do
    if pacman -Si "$p" &>/dev/null; then
      sudo pacman -S --needed --noconfirm "$p"
    fi
  done

  # Luciole: Noctalia's file manager, from Arch's extra repo (ready-built).
  # Earlier installs used the AUR's luciole-git, which conflicts with it and
  # pacman --noconfirm won't swap them, so remove luciole-git first (only the
  # package: your settings and the portal config stay).
  if pacman -Qq luciole-git &>/dev/null; then
    info "Replacing luciole-git (AUR) with luciole from the Arch repos"
    sudo pacman -Rdd --noconfirm luciole-git
  fi
  info "Installing Luciole"
  sudo pacman -S --needed --noconfirm luciole

  # Create ~/Desktop, ~/Documents, ~/Downloads, ~/Music, ~/Pictures, ~/Videos, ...
  xdg-user-dirs-update

  # Luciole's sidebar (Places) shows the folders in ~/.config/gtk-3.0/bookmarks.
  # GNOME fills that in at login with xdg-user-dirs-gtk, which needs a running
  # GNOME-style session (Umbriel doesn't run it), so add the same entries here.
  # Your own bookmarks are kept; entries already there aren't added twice.
  local bookmarks="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/bookmarks" dir name uri
  mkdir -p "$(dirname "$bookmarks")"
  touch "$bookmarks"
  for name in DOCUMENTS DOWNLOAD MUSIC PICTURES VIDEOS; do
    dir=$(xdg-user-dir "$name")
    [[ -n $dir && $dir != "$HOME" && -d $dir ]] || continue
    uri="file://${dir// /%20}"
    if ! awk -v u="$uri" '$1 == u { found = 1 } END { exit !found }' "$bookmarks"; then
      info "Adding $dir to the file manager's sidebar"
      printf '%s\n' "$uri" >> "$bookmarks"
    fi
  done

  # Make Luciole the default app for opening folders.
  xdg-mime default dev.noctalia.luciole.desktop inode/directory

  # Terminal for Luciole's "Open Terminal Here" (and other apps that ask
  # xdg-terminal-exec): kitty. Skipped if you've already chosen one.
  terminals="${XDG_CONFIG_HOME:-$HOME/.config}/xdg-terminals.list"
  if [[ ! -f $terminals ]]; then
    info "Setting kitty as the terminal for 'Open Terminal Here' ($terminals)"
    mkdir -p "$(dirname "$terminals")"
    printf '# Created by install-umbrinoc.sh\nkitty.desktop\n' > "$terminals"
  fi

  # Avahi: lets the file manager find shares and printers on the LAN.
  svc_enable avahi-daemon.service

  # nss-mdns: resolve *.local hostnames (e.g. smb://nas.local).
  if ! grep -qE '^hosts:.*mdns' /etc/nsswitch.conf; then
    info "Enabling .local hostname resolution in /etc/nsswitch.conf"
    sudo cp /etc/nsswitch.conf "/etc/nsswitch.conf.bak.$(date +%s)"
    if grep -qE '^hosts:.*\bresolve\b' /etc/nsswitch.conf; then
      sudo sed -i -E '/^hosts:/ s/\bresolve\b/mdns_minimal [NOTFOUND=return] resolve/' /etc/nsswitch.conf
    else
      sudo sed -i -E '/^hosts:/ s/\bdns\b/mdns_minimal [NOTFOUND=return] dns/' /etc/nsswitch.conf
    fi
  fi

  # Avahi and systemd-resolved both want port 5353 for mDNS — turn resolved's off.
  if systemctl is-active --quiet systemd-resolved; then
    sudo mkdir -p /etc/systemd/resolved.conf.d
    printf '[Resolve]\nMulticastDNS=no\n' | sudo tee /etc/systemd/resolved.conf.d/no-mdns.conf >/dev/null
    sudo systemctl restart systemd-resolved
  fi
}

# GNOME Keyring (stores share/Wi-Fi/app passwords), unlocked at login
step_keyring() {
  local login_pam f
  info "Installing GNOME Keyring"
  sudo pacman -S --needed --noconfirm "${PKGS_KEYRING[@]}"

  # Which PAM service handles your login: greetd (greeter) or login (TTY).
  if [[ $WITH_GREETER -eq 1 ]]; then
    sudo pacman -S --needed --noconfirm greetd   # provides /etc/pam.d/greetd
    login_pam=/etc/pam.d/greetd
  else
    login_pam=/etc/pam.d/login
  fi

  info "Configuring PAM so your login password unlocks the keyring ($login_pam)"
  for f in "$login_pam" /etc/pam.d/passwd; do
    if [[ -f $f ]]; then sudo cp "$f" "$f.bak.$(date +%s)"; fi
  done
  # On login: grab the password (auth) and unlock/create the "login" keyring (session).
  pam_add "$login_pam" auth    "auth       optional     pam_gnome_keyring.so"
  pam_add "$login_pam" session "session    optional     pam_gnome_keyring.so auto_start"
  # On `passwd`: change the keyring password too, so they stay the same.
  pam_add /etc/pam.d/passwd password "password   optional     pam_gnome_keyring.so"
}

step_noctalia() {
  install_pkg "$SHELL_PKG"
}

# GTK & Qt theming (adw-gtk3 + qt6ct, coloured by Noctalia).
# Follows Noctalia's GTK/Qt guide: adw-gtk3 for GTK apps, qt6ct for Qt apps
# (Qt 6; nothing installed here uses Qt 5, so qt5ct is left out).
# Noctalia's gtk3/gtk4/qt colour templates are switched on in
# config/noctalia/config.toml, and QT_QPA_PLATFORMTHEME in config/umbriel/cfg/environment.toml.
step_theming() {
  local qtct_cfg
  info "Installing GTK/Qt theming tools and cursor theme"
  sudo pacman -S --needed --noconfirm "${PKGS_THEMING[@]}"

  # Point qt6ct at the colour file Noctalia's Qt template writes (skipped if
  # you've already configured qt6ct).
  qtct_cfg="${XDG_CONFIG_HOME:-$HOME/.config}/qt6ct/qt6ct.conf"
  if [[ ! -f $qtct_cfg ]]; then
    info "Configuring qt6ct to use Noctalia's colours ($qtct_cfg)"
    mkdir -p "$(dirname "$qtct_cfg")/colors"
    cat > "$qtct_cfg" <<EOF
[Appearance]
color_scheme_path=${XDG_CONFIG_HOME:-$HOME/.config}/qt6ct/colors/noctalia.conf
custom_palette=true
style=Fusion
icon_theme=Adwaita
standard_dialogs=default
EOF
  fi

  # System-wide GTK defaults (dark adw-gtk3, capitaine cursors) via dconf, as in
  # CachyOS. Your own settings (e.g. from nwg-look) still take priority.
  info "Installing dconf defaults (etc/dconf)"
  if [[ -f /etc/dconf/profile/user ]] && ! cmp -s "$REPO_DIR/etc/dconf/profile/user" /etc/dconf/profile/user; then
    sudo cp /etc/dconf/profile/user "/etc/dconf/profile/user.bak.$(date +%s)"
  fi
  sudo install -Dm644 "$REPO_DIR/etc/dconf/profile/user" /etc/dconf/profile/user
  sudo install -Dm644 "$REPO_DIR/etc/dconf/db/local.d/00-arch-umbriel-noctalia.conf" \
    /etc/dconf/db/local.d/00-arch-umbriel-noctalia.conf
  # The same defaults under this repo's old name, from earlier installs.
  if [[ -f /etc/dconf/db/local.d/00-arch-niri-noctalia.conf ]]; then
    sudo rm -f /etc/dconf/db/local.d/00-arch-niri-noctalia.conf
  fi
  sudo dconf update
}

# Config files: Umbriel + Noctalia (from config/ in this repo)
step_config() {
  local cfg_home umbriel_dir umbriel_src noctalia_dir old shots_cfg
  cfg_home="${XDG_CONFIG_HOME:-$HOME/.config}"
  umbriel_dir="$cfg_home/umbriel"

  # Prepare the Umbriel config in a temp copy so the blur choice is part of the
  # comparison (and re-runs don't back up an unchanged config).
  umbriel_src=$(mktemp -d)
  cp -r "$REPO_DIR/config/umbriel/." "$umbriel_src/"
  if [[ $WITH_BLUR -eq 0 ]]; then
    info "Blur disabled (--no-blur)"
    sed -i '/^  "cfg\/blur.toml",$/d' "$umbriel_src/config.toml"
  fi

  install_config "$umbriel_src" "$umbriel_dir"
  rm -rf "$umbriel_src"

  # Noctalia: only config.toml is managed; other files in ~/.config/noctalia
  # (plugins, your own *.toml) are left alone.
  noctalia_dir="$cfg_home/noctalia"
  mkdir -p "$noctalia_dir"
  install_config "$REPO_DIR/config/noctalia/config.toml" "$noctalia_dir/config.toml"

  # Desktop portals: Luciole as the Open/Save file picker for other apps.
  # This replaces Umbriel's packaged umbriel-portals.conf, so it repeats its
  # default (Umbriel's portal, then GTK's). Applies from the next login.
  install_config "$REPO_DIR/config/xdg-desktop-portal/umbriel-portals.conf" \
    "$cfg_home/xdg-desktop-portal/umbriel-portals.conf"
  # Files older versions of this script wrote, now part of config.toml.
  for old in polkit.toml theming.toml; do
    if [[ -f $noctalia_dir/$old ]] && grep -q 'install-niri-noctalia\|install-umbrinoc\|polkit_agent' "$noctalia_dir/$old"; then
      mv "$noctalia_dir/$old" "$noctalia_dir/$old.bak.$(date +%Y%m%d-%H%M%S)"
    fi
  done

  # Screenshots: Noctalia takes them under Umbriel. Save them to
  # ~/Pictures/Screenshots (written here with the full path, so it doesn't
  # depend on ~ expansion). Skipped if you've set a screenshot folder yourself.
  mkdir -p "$HOME/Pictures/Screenshots"
  shots_cfg="$noctalia_dir/screenshots.toml"
  if ! grep -qsE '^\s*\[shell\.screenshot\]' "$noctalia_dir"/*.toml; then
    info "Saving Noctalia screenshots to ~/Pictures/Screenshots ($shots_cfg)"
    printf '# Created by install-umbrinoc.sh\n[shell.screenshot]\ndirectory = "%s"\n' \
      "$HOME/Pictures/Screenshots" > "$shots_cfg"
  fi

  if command -v umbriel >/dev/null && ! umbriel config validate -c "$umbriel_dir/config.toml"; then
    warn "Umbriel reports a config error in $umbriel_dir — see the log. Your previous config is in $umbriel_dir.bak.*"
  fi
}

# Greeter (greetd + noctalia-greeter)
step_greeter() {
  local greeter_cmd greetd_cfg=/etc/greetd/config.toml tmp current_dm
  sudo pacman -S --needed --noconfirm greetd
  install_pkg "$GREETER_PKG"

  greeter_cmd=$(command -v noctalia-greeter-session || echo /usr/bin/noctalia-greeter-session)

  info "Configuring greetd ($greetd_cfg)"
  sudo mkdir -p /etc/greetd
  if [[ -f $greetd_cfg ]]; then sudo cp "$greetd_cfg" "$greetd_cfg.bak.$(date +%s)"; fi

  # Replace only the [default_session] section, keep everything else (e.g. [terminal]).
  tmp=$(mktemp)
  if [[ -f $greetd_cfg ]]; then
    # shellcheck disable=SC2024  # the redirect writes our own temp file, on purpose
    sudo awk '
      /^\s*\[default_session\]/ { skip=1; next }
      /^\s*\[/                  { skip=0 }
      !skip
    ' "$greetd_cfg" > "$tmp"
  fi
  grep -q '^\s*\[terminal\]' "$tmp" || printf '[terminal]\nvt = 1\n\n' >> "$tmp"
  cat >> "$tmp" <<EOF

[default_session]
command = "$greeter_cmd"
user = "greeter"
EOF
  sudo install -m 644 "$tmp" "$greetd_cfg"
  rm -f "$tmp"

  info "Setting up greeter state/appearance sync"
  if command -v noctalia-greeter-apply-appearance >/dev/null; then
    sudo noctalia-greeter-apply-appearance --setup-system || warn "Greeter appearance setup failed (non-fatal)."
  fi

  # Disable whatever display manager is currently active.
  if [[ -L /etc/systemd/system/display-manager.service ]]; then
    current_dm=$(basename "$(readlink -f /etc/systemd/system/display-manager.service)")
    if [[ $current_dm != greetd.service ]]; then
      info "Disabling current display manager: $current_dm"
      sudo systemctl disable "$current_dm"
    fi
  fi

  info "Enabling greetd"
  sudo systemctl enable greetd.service
}

# Step list: function | title shown on screen.
STEP_FN=(step_update step_cachyos step_packages step_aur step_amd step_desktop step_zsh step_fonts step_files
         step_keyring step_noctalia step_theming step_config
         step_greeter)
STEP_TITLE=(
  "Updating Arch"
  "CachyOS repos, mirrors and kernel"
  "Packages from the repos"
  "AUR helper (paru)"
  "AMD GPU drivers"
  "Umbriel and desktop tools"
  "zsh, Starship and fastfetch"
  "Fonts"
  "Luciole, phones and network shares"
  "GNOME Keyring"
  "Noctalia shell"
  "GTK and Qt theming"
  "Config files (Umbriel, Noctalia)"
  "Login screen (Noctalia greeter)"
)
N=${#STEP_FN[@]}
declare -a STATE   # pending | running | done | skipped | failed

# ═════════════════════════════════════════════════════════════════════════════
#  Progress screen
# ═════════════════════════════════════════════════════════════════════════════

BANNER=(
"██╗   ██╗███╗   ███╗██████╗ ██████╗ ██╗███╗   ██╗ ██████╗  ██████╗"
"██║   ██║████╗ ████║██╔══██╗██╔══██╗██║████╗  ██║██╔═══██╗██╔════╝"
"██║   ██║██╔████╔██║██████╔╝██████╔╝██║██╔██╗ ██║██║   ██║██║     "
"██║   ██║██║╚██╔╝██║██╔══██╗██╔══██╗██║██║╚██╗██║██║   ██║██║     "
"╚██████╔╝██║ ╚═╝ ██║██████╔╝██║  ██║██║██║ ╚████║╚██████╔╝╚██████╗"
" ╚═════╝ ╚═╝     ╚═╝╚═════╝ ╚═╝  ╚═╝╚═╝╚═╝  ╚═══╝ ╚═════╝  ╚═════╝"
)
SUBTITLE_PLAIN="umbriel · noctalia · arch linux $SYM_DASH desktop installer"
START=$(date +%s)
UI_ACTIVE=0
STEP_PID=""
SUDO_KEEPALIVE=""
SUDO_DIR=""
BUILD_CONF_DIR=""

term_cols()  { tput cols 2>/dev/null || echo 80; }
term_lines() { tput lines 2>/dev/null || echo 40; }

center() {  # center <text-without-colour-codes> <coloured-text>
  local pad=$(( ($(term_cols) - ${#1}) / 2 ))
  if (( pad < 0 )); then pad=0; fi
  printf '%*s%s' "$pad" '' "$2"
}

banner() {
  local i
  if (( $(term_cols) >= 70 )); then
    for i in "${!BANNER[@]}"; do
      if [[ -n $RST ]]; then
        center "${BANNER[i]}" "${GRAD[i]}${BANNER[i]}${RST}"
      else
        center "${BANNER[i]}" "${BANNER[i]}"
      fi
      printf '%s\n' "$EL"
    done
  else
    center "UMBRINOC" "${BOLD}${ACC}UMBRINOC${RST}"; printf '%s\n' "$EL"
  fi
  center "$SUBTITLE_PLAIN" "${MUT}umbriel · noctalia · arch linux ${ACC}${SYM_DASH}${MUT} desktop installer${RST}"
  printf '%s\n' "$EL"
}

draw_header() {
  local cols done=0 i pct barw fill elapsed bar_on bar_off plain
  cols=$(term_cols)
  for ((i = 0; i < N; i++)); do
    case ${STATE[i]} in done|skipped) done=$((done + 1)) ;; esac
  done
  pct=$(( done * 100 / N ))
  elapsed=$(( $(date +%s) - START ))

  printf '\e[H\e[K\n'
  # Hide the big banner on short terminals so the checklist still fits.
  if (( $(term_lines) >= N + 17 )); then banner; else
    center "UMBRINOC $SYM_DASH desktop installer" "${BOLD}${ACC}UMBRINOC${RST}${MUT} $SYM_DASH desktop installer${RST}"; printf '\e[K\n'
  fi
  printf '\e[K\n'

  barw=$(( cols - 30 ))
  if (( barw > 60 )); then barw=60; fi
  if (( barw < 10 )); then barw=10; fi
  fill=$(( done * barw / N ))
  printf -v bar_on '%*s' "$fill" ''; bar_on=${bar_on// /█}
  printf -v bar_off '%*s' "$((barw - fill))" ''; bar_off=${bar_off// /░}
  printf -v plain '%3d%%  %s%s  %d/%d  %02d:%02d' "$pct" "$bar_on" "$bar_off" "$done" "$N" $((elapsed / 60)) $((elapsed % 60))
  center "$plain" "$(printf '%s%3d%%%s  %s%s%s%s%s  %s%d/%d  %02d:%02d%s' \
    "$BOLD$TXT" "$pct" "$RST" "$ACC" "$bar_on" "$BAR_OFF" "$bar_off" "$RST" \
    "$MUT" "$done" "$N" $((elapsed / 60)) $((elapsed % 60)) "$RST")"
  printf '\e[K\n\e[K\n'
}

# Log text for the screen: no colour codes, and on the Linux console only plain
# ASCII (its font can't draw characters like — or ✔ that appear in the log).
screen_safe() {
  sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g' | if [[ ${TERM:-} == linux ]]; then
    sed 's/—/-/g; s/–/-/g' | LC_ALL=C tr -cd '\11\12\15\40-\176'
  else cat; fi
}

# Latest non-empty log line, without carriage-return progress.
last_log_line() {
  tail -n 20 "$LOG" 2>/dev/null | screen_safe | awk -F'\r' '{print $NF}' \
    | grep -v '^[[:space:]]*$' | tail -n 1
}

draw() {
  local frame=$1 cols left i icon col title last
  cols=$(term_cols)
  draw_header
  left=$(( (cols - 52) / 2 ))
  if (( left < 2 )); then left=2; fi
  for ((i = 0; i < N; i++)); do
    title=${STEP_TITLE[i]}
    case ${STATE[i]} in
      done)    icon="${GRN}${SYM_OK}"; col=$MUT ;;
      running) icon="${ACC}${SPIN[frame % ${#SPIN[@]}]}"; col="$BOLD$TXT" ;;
      failed)  icon="${RED}${SYM_FAIL}"; col="$BOLD$RED" ;;
      skipped) icon="${BAR_OFF}${SYM_SKIP}"; col=$BAR_OFF; title="$title (skipped)" ;;
      *)       icon="${BAR_OFF}${SYM_TODO}"; col=$BAR_OFF ;;
    esac
    printf '%*s%s%s  %s%s%s\e[K\n' "$left" '' "$icon" "$RST" "$col" "$title" "$RST"
  done
  last=$(last_log_line | cut -c1-$(( cols - left - 4 )))
  printf '\e[K\n%*s%s%s %s%s\e[K\n\e[K\n' "$left" '' "$DIM$MUT" "$SYM_ARROW" "$last" "$RST"
  center "Full log: ~/${LOG##*/}   ·   Ctrl+C to cancel" "${DIM}${MUT}Full log: ~/${LOG##*/}   ·   Ctrl+C to cancel${RST}"
  printf '\e[K\e[J'
}

ui_start() { printf '\e[?1049h\e[?25l\e[2J'; UI_ACTIVE=1; }   # alternate screen, hide cursor
ui_stop()  { if [[ $UI_ACTIVE -eq 1 ]]; then printf '\e[?25h\e[?1049l'; UI_ACTIVE=0; fi; }

cleanup() {
  ui_stop
  if [[ -n $STEP_PID ]]; then kill "$STEP_PID" 2>/dev/null; fi
  if [[ -n $SUDO_KEEPALIVE ]]; then kill "$SUDO_KEEPALIVE" 2>/dev/null; fi
  if [[ -n $SUDO_DIR ]]; then rm -rf "$SUDO_DIR"; fi   # deletes the saved password
  if [[ -n $BUILD_CONF_DIR ]]; then rm -rf "$BUILD_CONF_DIR"; fi
  rm -f "$WARN_FILE"
}
trap cleanup EXIT
trap 'cleanup; trap - EXIT; printf "\nCancelled. Log: %s\n" "$LOG"; exit 130' INT TERM

# Run step $1. Returns 0 on success, 1 on failure.
run_step() {
  local i=$1 frame=0 rc
  STATE[i]=running
  printf '\n════ [%d/%d] %s ════\n' "$((i + 1))" "$N" "${STEP_TITLE[i]}" >> "$LOG"

  if [[ $VERBOSE -eq 1 ]]; then
    printf '\n%s==> [%d/%d] %s%s\n' "$BOLD$ACC" "$((i + 1))" "$N" "${STEP_TITLE[i]}" "$RST"
    ( set -e; "${STEP_FN[i]}" ) 2>&1 | tee -a "$LOG"
    rc=${PIPESTATUS[0]}
  else
    ( set -e; "${STEP_FN[i]}" ) >> "$LOG" 2>&1 < /dev/null &
    STEP_PID=$!
    while kill -0 "$STEP_PID" 2>/dev/null; do
      draw "$frame"; frame=$((frame + 1)); sleep 0.1
    done
    wait "$STEP_PID"; rc=$?
    STEP_PID=""
  fi

  if [[ $rc -eq 0 ]]; then STATE[i]="done"; else STATE[i]=failed; fi
  [[ $VERBOSE -eq 1 ]] || draw "$frame"
  return "$rc"
}

# Ask what to do after a failed step. Sets CHOICE to r, s or q.
CHOICE=""
failure_menu() {
  local i=$1 key cols
  cols=$(term_cols)
  if [[ $VERBOSE -eq 0 ]]; then
    # The error panel replaces the checklist so everything fits on one screen.
    printf '\e[2J'; draw_header
    center "$SYM_FAIL Step $((i + 1))/$N failed: ${STEP_TITLE[i]}" \
      "${BOLD}${RED}${SYM_FAIL} Step $((i + 1))/$N failed: ${RST}${BOLD}${STEP_TITLE[i]}${RST}"
    printf '\n\n      %sLast lines of the log:%s\n' "$MUT" "$RST"
    tail -n 12 "$LOG" | screen_safe | cut -c1-$(( cols - 12 )) \
      | sed "s/^/      ${MUT}│${RST} /"
    printf '\n      %sFull log: %s%s\n' "$DIM$MUT" "$LOG" "$RST"
  else
    printf '\n%s%s Step %d/%d failed: %s%s  (log: %s)\n' "$BOLD$RED" "$SYM_FAIL" "$((i + 1))" "$N" "${STEP_TITLE[i]}" "$RST" "$LOG"
  fi
  if [[ $ASSUME_YES -eq 1 ]]; then CHOICE=q; return; fi
  printf '\n      %s[r]%s retry   %s[s]%s skip   %s[q]%s quit and show the log  ' \
    "$ACC" "$RST" "$ACC" "$RST" "$ACC" "$RST"
  while true; do
    read -rsn1 key < /dev/tty
    case $key in r|R) CHOICE=r; return ;; s|S) CHOICE=s; return ;; q|Q) CHOICE=q; return ;; esac
  done
}

# ═════════════════════════════════════════════════════════════════════════════
#  Start: questions first, then the progress screen
# ═════════════════════════════════════════════════════════════════════════════

if [[ $AMD_GPU == auto ]]; then
  if has_amd_gpu; then AMD_GPU=yes; else AMD_GPU=no; fi
fi

clear 2>/dev/null || true
echo; banner; echo
printf '  %sThis will install and set up:%s\n' "$BOLD" "$RST"
printf '   %s%s%s Umbriel, %s%s\n' "$ACC" "$SYM_DOT" "$RST" "$SHELL_PKG" "$([[ $WITH_GREETER -eq 1 ]] && echo ", $GREETER_PKG (login screen)")"
if [[ $AMD_GPU == yes ]]; then
  printf '   %s%s%s AMD GPU drivers\n' "$ACC" "$SYM_DOT" "$RST"
else
  printf '   %s%s No AMD GPU found, so the AMD driver step will be skipped (use --amd-gpu to force it).%s\n' "$MUT" "$SYM_DOT" "$RST"
fi
if [[ $WITH_CACHYOS -eq 1 ]]; then
  if cachyos_enabled || cpu_supports x86-64-v3; then
    printf '   %s%s%s CachyOS repos (optimised packages), fastest mirrors, update notifier and the CachyOS kernel\n' "$ACC" "$SYM_DOT" "$RST"
  else
    WITH_CACHYOS=0
    printf '   %s%s This CPU is older than x86-64-v3, which CachyOS needs, so its repos and kernel are skipped.%s\n' "$MUT" "$SYM_DOT" "$RST"
  fi
fi
printf '   %s%s%s kitty, zsh + Starship, fonts, Luciole, GNOME Keyring, GTK/Qt theming\n' "$ACC" "$SYM_DOT" "$RST"
printf '   %s%s%s your Umbriel + Noctalia config (an existing one is backed up first)\n\n' "$ACC" "$SYM_DOT" "$RST"

confirm "Continue?" || exit 0

# Every other question is asked now, so nothing interrupts the install later.
if [[ $WITH_CACHYOS -eq 1 ]] && ! cachyos_enabled; then
  confirm "Add the CachyOS repos and kernel? (faster builds of your packages, fastest mirrors, update notifier; boots CachyOS by default, Arch stays as a fallback)" || WITH_CACHYOS=0
fi
WANT_MULTILIB=1
if ! multilib_enabled; then
  confirm "Enable the [multilib] repo? (32-bit libraries, needed by Steam and Proton)" || WANT_MULTILIB=0
fi
REMOVE_AMDVLK=0
if [[ $AMD_GPU == yes ]] && pacman -Qq amdvlk &>/dev/null; then
  confirm "Remove AMDVLK? (discontinued AMD Vulkan driver that can override the better RADV)" && REMOVE_AMDVLK=1
fi
REMOVE_NIRI=0
if pacman -Qq niri &>/dev/null; then
  confirm "Remove niri? (replaced by Umbriel; your ~/.config/niri is kept)" && REMOVE_NIRI=1
fi
REMOVE_NAUTILUS=0
if pacman -Qq nautilus &>/dev/null; then
  confirm "Remove Nautilus? (replaced by Luciole)" && REMOVE_NAUTILUS=1
fi

# sudo: ask for the password once here, then hand it to every later sudo call
# (including the ones inside makepkg and paru), so nothing can stop and wait
# for a password behind the progress screen.
#   - The password is kept in a file only you can read, in your runtime
#     directory (in memory, not on disk), and deleted when the installer exits.
#   - A small `sudo` wrapper first on PATH runs the real sudo with -A, which
#     makes sudo ask that file (via SUDO_ASKPASS) instead of the terminal.
REAL_SUDO=$(command -v sudo)
sudo_needs_password() {
  "$REAL_SUDO" -k 2>/dev/null          # forget any cached login, then test
  ! "$REAL_SUDO" -n true 2>/dev/null
}
if sudo_needs_password; then
  [[ -t 0 ]] || die "sudo needs your password but there's no terminal to ask in. Run the installer interactively."
  SUDO_DIR=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/umbrinoc-sudo.XXXXXX")
  chmod 700 "$SUDO_DIR"
  printf '\n%s::%s Your password is needed for sudo. It is asked once and reused for the whole install.\n' "$ACC" "$RST"
  sudo_ok=0
  for _ in 1 2 3; do
    read -rsp "   Password: " SUDO_PW < /dev/tty; echo
    if printf '%s\n' "$SUDO_PW" | "$REAL_SUDO" -S -p '' -v 2>/dev/null; then sudo_ok=1; break; fi
    printf '   %sSorry, try again.%s\n' "$RED" "$RST"
  done
  [[ $sudo_ok -eq 1 ]] || die "Wrong password three times."
  ( umask 077; printf '%s\n' "$SUDO_PW" > "$SUDO_DIR/pw" )
  unset SUDO_PW
  printf '#!/bin/sh\ncat %q\n' "$SUDO_DIR/pw" > "$SUDO_DIR/askpass"
  mkdir -m 700 "$SUDO_DIR/bin"
  printf '#!/bin/sh\nexec %q -A "$@"\n' "$REAL_SUDO" > "$SUDO_DIR/bin/sudo"
  chmod 700 "$SUDO_DIR/askpass" "$SUDO_DIR/bin/sudo"
  export SUDO_ASKPASS="$SUDO_DIR/askpass"
  export PATH="$SUDO_DIR/bin:$PATH"
fi
# Keep sudo's login fresh too, so most calls don't even need the password file.
( while kill -0 "$$" 2>/dev/null; do sudo -n -v 2>/dev/null; sleep 50; done ) &
SUDO_KEEPALIVE=$!

# Faster AUR builds for this install only. Arch's makepkg.conf is tuned for its
# official packages: link-time optimisation (slow to link big C++ programs such
# as Umbriel), debug builds plus an extra -debug package, and each package's
# test suite. Here AUR packages are built without those, and the built package
# isn't compressed because it's installed straight away. Your makepkg.conf is
# not changed: this temporary config loads it (plus /etc/makepkg.conf.d/ and
# your own ~/.config/pacman/makepkg.conf) and adds the overrides last, which is
# where makepkg looks first. It's deleted when the installer exits.
BUILD_CONF_DIR=$(mktemp -d)
cat > "$BUILD_CONF_DIR/makepkg.conf" <<'EOF'
source /etc/makepkg.conf
for _conf in /etc/makepkg.conf.d/*.conf; do [[ -r $_conf ]] && source "$_conf"; done
for _conf in "${XDG_CONFIG_HOME:-$HOME/.config}/pacman/makepkg.conf" "$HOME/.makepkg.conf"; do
  if [[ -r $_conf ]]; then source "$_conf"; break; fi
done
unset _conf
OPTIONS+=('!debug' '!lto')
BUILDENV+=('!check')
PKGEXT='.pkg.tar'
EOF
export MAKEPKG_CONF="$BUILD_CONF_DIR/makepkg.conf"
export PKGEXT='.pkg.tar'

# Start a fresh log (keeping the previous one as .old).
if [[ -f $LOG ]]; then mv -f "$LOG" "$LOG.old"; fi
{
  echo "UMBRINOC installer — $(date)"
  echo "repo: $REPO_DIR ($(git -C "$REPO_DIR" rev-parse --short HEAD 2>/dev/null || echo 'no git'))"
  echo "options: $*"
  echo "AMD GPU: $AMD_GPU   CachyOS: $WITH_CACHYOS   multilib: $WANT_MULTILIB   greeter: $WITH_GREETER   blur: $WITH_BLUR"
  echo "graphics devices (PCI):"; list_gpus
} > "$LOG"

for ((i = 0; i < N; i++)); do STATE[i]=pending; done
# Look steps up by name, so adding steps never shifts these.
step_index() { local j; for j in "${!STEP_FN[@]}"; do [[ ${STEP_FN[j]} == "$1" ]] && { echo "$j"; return; }; done; }
[[ $AMD_GPU == yes ]]     || STATE[$(step_index step_amd)]=skipped
[[ $WITH_CACHYOS -eq 1 ]] || STATE[$(step_index step_cachyos)]=skipped
[[ $WITH_GREETER -eq 1 ]] || STATE[$(step_index step_greeter)]=skipped

[[ $VERBOSE -eq 1 ]] || ui_start

i=0
while (( i < N )); do
  if [[ ${STATE[i]} == skipped ]]; then i=$((i + 1)); continue; fi
  # Not `if run_step`: bash ignores `set -e` inside anything called from an
  # if/&&/|| test, which would stop steps from failing on errors.
  run_step "$i"; rc=$?
  if [[ $rc -eq 0 ]]; then i=$((i + 1)); continue; fi
  failure_menu "$i"
  case $CHOICE in
    r) STATE[i]=pending; [[ $VERBOSE -eq 1 ]] || printf '\e[2J' ;;
    s) STATE[i]=skipped; warn "Skipped after an error: ${STEP_TITLE[i]} (details in the log)"
       [[ $VERBOSE -eq 1 ]] || printf '\e[2J'; i=$((i + 1)) ;;
    *) cleanup; trap - EXIT
       printf '\nInstall stopped at: %s\nFull log: %s\n' "${STEP_TITLE[i]}" "$LOG"
       if [[ $ASSUME_YES -eq 0 ]] && command -v less >/dev/null; then less -R +G "$LOG"; fi
       exit 1 ;;
  esac
done

sleep 0.3
ui_stop

# ── Summary (printed to the normal screen so it stays in your scrollback) ──
ELAPSED=$(( $(date +%s) - START ))
clear 2>/dev/null || true
echo; banner; echo
center "$SYM_OK All done in $((ELAPSED / 60))m $((ELAPSED % 60))s" "${BOLD}${GRN}${SYM_OK} All done in $((ELAPSED / 60))m $((ELAPSED % 60))s${RST}"
printf '\n\n'

if [[ -s $WARN_FILE ]]; then
  printf '  %sWorth a look:%s\n' "$BOLD$YLW" "$RST"
  sort -u "$WARN_FILE" | screen_safe | sed "s/^/   ${YLW}!${RST} /"
  echo
fi

printf '  %sNext:%s\n' "$BOLD" "$RST"
if [[ $WITH_GREETER -eq 1 ]]; then
  printf '   %s%s%s Reboot, then pick %sUmbriel%s at the Noctalia login screen.\n' "$ACC" "$SYM_DOT" "$RST" "$ACC" "$RST"
else
  printf '   %s%s%s Log out and start Umbriel from a TTY with: %sstart-umbriel%s\n' "$ACC" "$SYM_DOT" "$RST" "$ACC" "$RST"
fi
if [[ $WITH_CACHYOS -eq 1 ]] && cachyos_enabled; then
  printf '   %s%s%s After the reboot you run the CachyOS kernel; %sArch Linux (linux)%s in the boot menu is the fallback.\n' "$ACC" "$SYM_DOT" "$RST" "$ACC" "$RST"
fi
printf '   %s%s%s Press %sMod+Shift+/%s in Umbriel to see all keybinds.\n' "$ACC" "$SYM_DOT" "$RST" "$BOLD" "$RST"
printf '   %s%s%s Full log: %s\n\n' "$ACC" "$SYM_DOT" "$RST" "$LOG"

if [[ $ASSUME_YES -eq 0 && $WITH_GREETER -eq 1 ]]; then
  if confirm "Reboot now?"; then sudo systemctl reboot; fi
fi
