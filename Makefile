.PHONY: help deps list run eject

ISO?=
DISK?=

help:
	@echo "Targets:"
	@echo "  make deps           Install required tools (wimlib via Homebrew)"
	@echo "  make list           List disks to identify your USB device"
	@echo "  make run ISO=... DISK=/dev/diskX   Create Windows 11 USB"
	@echo "  make eject DISK=/dev/diskX         Eject the USB device"

deps:
	@which brew >/dev/null 2>&1 || { echo "Homebrew is required: https://brew.sh"; exit 1; }
	brew list --versions wimlib >/dev/null 2>&1 || brew install wimlib

list:
	diskutil list | cat

run:
	@if [ -z "$(ISO)" ] || [ -z "$(DISK)" ]; then \
		echo "Usage: make run ISO=/path/to/Win11.iso DISK=/dev/diskX"; \
		exit 1; \
	fi
	bash make-win11-usb.sh $(ISO) $(DISK)

eject:
	@if [ -z "$(DISK)" ]; then \
		echo "Usage: make eject DISK=/dev/diskX"; \
		exit 1; \
	fi
	diskutil eject $(DISK)
