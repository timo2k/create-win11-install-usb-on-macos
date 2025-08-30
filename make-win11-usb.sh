#!/usr/bin/env bash
set -euo pipefail

# --- Configuration (you can adjust) ---
USB_LABEL="WIN11"
SPLIT_SIZE_MB=4000   # 4000 MB, sicher < 4GB für FAT32
ISO_MOUNT_BASE="/Volumes/WIN11ISO"

# --- Helper functions ---
die() { echo "❌ $*" >&2; exit 1; }
info() { echo "➡️  $*"; }
ok() { echo "✅ $*"; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Command '$1' not found. Please install."
}

confirm() {
  read -r -p "$1 [y/N] " ans
  case "${ans:-}" in [yY][eE][sS]|[yY]) return 0 ;; *) return 1 ;; esac
}

# --- Voraussetzungen prüfen ---
require_cmd diskutil
require_cmd hdiutil
require_cmd rsync
require_cmd wimlib-imagex || die "wimlib is missing. Install via Homebrew:  brew install wimlib"

# --- Arguments / Inputs ---
ISO_PATH="${1-}"
DISK_ID="${2-}"

if [[ -z "${ISO_PATH}" ]]; then
  read -r -p "Path to the Windows ISO: " ISO_PATH
fi
[[ -f "$ISO_PATH" ]] || die "ISO not found: $ISO_PATH"

if [[ -z "${DISK_ID}" ]]; then
  echo "Available disks:"
  diskutil list
  echo
  read -r -p "Target disk (e.g., /dev/disk3): " DISK_ID
fi
[[ "$DISK_ID" =~ ^/dev/disk[0-9]+$ ]] || die "Invalid disk ID: $DISK_ID"

# Final safety prompt
echo
echo "⚠️  ALL data on $DISK_ID will be erased and reformatted as FAT32 (label: $USB_LABEL)."
confirm "Proceed?" || die "Aborted."

# --- Prepare ISO mount point ---
ISO_MOUNT="$ISO_MOUNT_BASE"
if [[ -d "$ISO_MOUNT" ]]; then
  ISO_MOUNT="${ISO_MOUNT_BASE}_$(date +%s)"
fi
mkdir -p "$ISO_MOUNT"

cleanup() {
  set +e
  if mount | grep -q "on $ISO_MOUNT "; then
    hdiutil detach "$ISO_MOUNT" >/dev/null 2>&1
  fi
  # Do not automatically eject USB — the user can do it at the end.
}
trap cleanup EXIT

# --- Erase & format the USB stick ---
info "Erasing and formatting $DISK_ID as FAT32 (MBR) with label '$USB_LABEL'..."
sudo diskutil eraseDisk MS-DOS "$USB_LABEL" MBR "$DISK_ID" \
  || die "Formatting failed."
ok "USB formatted."

USB_VOL="/Volumes/$USB_LABEL"
[[ -d "$USB_VOL" ]] || die "USB volume not mounted at $USB_VOL."

# --- Mount ISO ---
info "Mounting ISO to $ISO_MOUNT ..."
hdiutil attach -nobrowse -readonly -mountpoint "$ISO_MOUNT" "$ISO_PATH" >/dev/null \
  || die "Failed to mount ISO."
ok "ISO mounted: $ISO_MOUNT"

# --- Copy (everything except install.wim/.esd) ---
info "Copying ISO contents (excluding large install.wim/.esd) to the USB stick ..."
rsync -avh --progress \
  --exclude="sources/install.wim" \
  --exclude="sources/install.esd" \
  "$ISO_MOUNT"/ "$USB_VOL"/

mkdir -p "$USB_VOL/sources"

# --- Handle WIM/ESD ---
INSTALL_WIM="$ISO_MOUNT/sources/install.wim"
INSTALL_ESD="$ISO_MOUNT/sources/install.esd"

if [[ -f "$INSTALL_WIM" ]]; then
  info "Splitting install.wim into ${SPLIT_SIZE_MB}MB chunks ..."
  wimlib-imagex split "$INSTALL_WIM" "$USB_VOL/sources/install.swm" "$SPLIT_SIZE_MB" \
    || die "WIM splitting failed."
  ok "install.swm, install2.swm, ... created."

elif [[ -f "$INSTALL_ESD" ]]; then
  esd_size=$(stat -f%z "$INSTALL_ESD")
  # 4 GiB in bytes (FAT32 limit)
  four_gib=$((4*1024*1024*1024 - 1024*1024)) # some headroom
  if (( esd_size < four_gib )); then
    info "install.esd < 4GB — copying directly ..."
    rsync -avh --progress "$INSTALL_ESD" "$USB_VOL/sources/install.esd"
    ok "install.esd copied."
  else
    info "install.esd > 4GB — convert to WIM and split ..."
    TMP_WIM="$(mktemp -t install.XXXXXX).wim"
    info "Converting ESD → WIM (this may take a while) ..."
    wimlib-imagex export "$INSTALL_ESD" all "$TMP_WIM" \
      || die "ESD→WIM conversion failed."
    info "Splitting converted WIM into ${SPLIT_SIZE_MB}MB chunks ..."
    wimlib-imagex split "$TMP_WIM" "$USB_VOL/sources/install.swm" "$SPLIT_SIZE_MB" \
      || die "WIM splitting after conversion failed."
    rm -f "$TMP_WIM"
    ok "install.swm, install2.swm, ... created."
  fi
else
  die "Neither sources/install.wim nor sources/install.esd found in the ISO."
fi

# --- Finish ---
sync
hdiutil detach "$ISO_MOUNT" >/dev/null || true
ok "Done. You can now safely eject the drive:  diskutil eject $DISK_ID"
echo "📌 Boot note: In UEFI choose 'EFI USB Device' and install normally."
