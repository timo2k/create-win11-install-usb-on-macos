## Create a Windows 11 Install USB on macOS

This repository contains a single script, `make-win11-usb.sh`, that creates a bootable Windows 11 USB installer on macOS. It handles FAT32 limitations by splitting the large Windows image (`install.wim`) into multiple `*.swm` files, or converts `install.esd` to WIM and then splits it if needed.

> ⚠️ WARNING: This process ERASES the selected USB drive completely. Double‑check the disk identifier before proceeding.


### Requirements

- macOS
- `diskutil`, `hdiutil`, `rsync` (preinstalled on macOS)
- `wimlib-imagex` (install via Homebrew)

Install wimlib with Homebrew:

```bash
brew install wimlib
```


### What the script does

1. Prompts for or accepts the Windows ISO path and target disk (e.g., `/dev/disk3`).
2. Erases and formats the target disk as FAT32 (MBR) with a label (default: `WIN11`).
3. Mounts the Windows ISO read-only.
4. Copies all ISO contents to the USB except `sources/install.wim` and `sources/install.esd`.
5. Handles large image files under FAT32's 4 GiB limit:
   - If `install.wim` exists: splits it into `install.swm`, `install2.swm`, ...
   - If only `install.esd` exists:
     - If `< 4 GiB`: copies it directly.
     - If `≥ 4 GiB`: converts ESD → WIM, then splits to `*.swm`.
6. Syncs and detaches the ISO mount.


### Usage

Quick start (Makefile):

```bash
make deps
make list
make run ISO=/path/to/Win11.iso DISK=/dev/diskX
# ... after the process finishes
make eject DISK=/dev/diskX
```

You can also run the script non-interactively by providing both arguments, or interactively to be prompted.

Identify your target disk:

```bash
diskutil list
```

Run the script (non-interactive):

```bash
bash make-win11-usb.sh /path/to/Win11.iso /dev/diskX
```

Run the script (interactive prompts):

```bash
bash make-win11-usb.sh
```

After completion, eject the USB drive:

```bash
diskutil eject /dev/diskX
```

Boot note: In UEFI, choose "EFI USB Device" and proceed with installation.


### Configurable variables

Edit these at the top of `make-win11-usb.sh` if desired:

- `USB_LABEL` — volume label for the USB drive (default: `WIN11`).
- `SPLIT_SIZE_MB` — split size in megabytes for `install.wim`/converted WIM (default: `4000`, safely < 4 GiB).
- `ISO_MOUNT_BASE` — base mount point for the ISO (default: `/Volumes/WIN11ISO`).


### Troubleshooting

- Command not found: `wimlib-imagex`
  - Install via Homebrew: `brew install wimlib`
- Permission denied / requires password
  - Formatting uses `sudo`. You may be prompted for your password.
- "Failed to mount ISO"
  - Ensure the ISO path is correct and accessible. Try mounting the ISO in Finder to verify it is valid.
- USB volume not mounted after formatting
  - Reconnect the USB drive or check `diskutil list` for the correct identifier. Ensure no other process is using the disk.
- Windows setup can't find installation files
  - Verify that `sources/install.swm` (and subsequent `install2.swm`, etc.) exist on the USB. Do not rename these files.


### Notes and limitations

- The USB is formatted as FAT32 (MBR) for broad UEFI compatibility and to satisfy Windows installer expectations.
- FAT32 imposes a < 4 GiB per-file limit; this is why the script splits large image files.
- The script does not create multiple partitions or NTFS; it focuses on a single FAT32 partition approach that works on Macs.


### Safety checklist

- Confirm the target disk (e.g., `/dev/disk3`) is the USB drive, not your system disk.
- Back up any important data from the USB drive before running the script.


### License

MIT License. See `LICENSE` if present, otherwise use at your own discretion.
