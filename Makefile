SHELL := /bin/bash
.DEFAULT_GOAL := help
IMAGE ?= out/fedora-bpi-m4.img
DEVICE ?=
RELEASE ?= 45
IMAGE_SIZE ?= 1G
EXTRA_PACKAGES ?=
export IMAGE DEVICE RELEASE IMAGE_SIZE EXTRA_PACKAGES
.PHONY: help build flash test clean
help:
	@echo 'make build [IMAGE=out/fedora-bpi-m4.img IMAGE_SIZE=2G]; make flash DEVICE=/dev/sdX; make clean'
	@echo 'Options: IMAGE (out/fedora-bpi-m4.img), IMAGE_SIZE (1G), RELEASE (45), EXTRA_PACKAGES (optional), DEVICE (required for flash).'
	@echo 'Configure the OS through system-config/ and user-config/. Run make as your user.'
build:
	@sudo env RELEASE="$$RELEASE" IMAGE_SIZE="$$IMAGE_SIZE" EXTRA_PACKAGES="$$EXTRA_PACKAGES" ./bootstrap-rootfs.sh "$$IMAGE"
flash: build
	@set -euo pipefail; \
	[[ -n $$DEVICE ]] || { echo 'Usage: make flash DEVICE=/dev/sdX [IMAGE=out/fedora-bpi-m4.img]' >&2; exit 2; }; \
	[[ -f $$IMAGE && -s $$IMAGE ]] || { echo 'Image must be an existing nonempty regular file.' >&2; exit 2; }; \
	[[ -b $$DEVICE ]] || { echo 'DEVICE must be the selected whole SD block device.' >&2; exit 2; }; \
	device_type=$$(lsblk -dnro TYPE -- "$$DEVICE"); \
	[[ $$device_type == disk ]] || { echo 'Select the whole SD device, not a partition.' >&2; exit 2; }; \
	mounts=$$(lsblk -nro MOUNTPOINTS -- "$$DEVICE"); \
	[[ -z $${mounts//[[:space:]]/} ]] || { echo 'Unmount the selected device and all its partitions first.' >&2; exit 2; }; \
	image_bytes=$$(stat -Lc %s -- "$$IMAGE"); device_bytes=$$(lsblk -bdnro SIZE -- "$$DEVICE"); \
	[[ $$image_bytes -le $$device_bytes ]] || { echo 'Image is larger than the selected device.' >&2; exit 2; }; \
	printf 'Manual SD flash commands (overwrites the selected device):\nsudo dd if=%q of=/dev/null bs=1M count=64 iflag=direct,fullblock status=none &&\nsudo dd if=%q of=%q bs=4M oflag=direct conv=fsync,notrunc status=progress\n' "$$DEVICE" "$$IMAGE" "$$DEVICE"; \
	sudo dd if="$$DEVICE" of=/dev/null bs=1M count=64 iflag=direct,fullblock status=none; \
	sudo dd if="$$IMAGE" of="$$DEVICE" bs=4M oflag=direct conv=fsync,notrunc status=progress

test:
	bash -n bootstrap-rootfs.sh
	PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -v

clean:
	rm -rf -- out ./*.img ./*.raw ./*.tmp .pytest_cache
