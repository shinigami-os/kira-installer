# The kernel, its initramfs and the base are the published ones, fetched like `flux sys upgrade` does and checked
# with flux's own key. A local build is used instead with KERNEL=, KIRA_BASE_INITRAMFS= and KIRA_BASE_ROOTFS=
# (../shinigami/arch/x86/boot/bzImage, ../kira-base/build/initramfs.cpio.gz, ../kira-base/build/rootfs.tar.xz).
CACHE ?= https://dl.kira-linux.com/cache
BASE_REPO ?= https://github.com/shinigami-os/kira-base
# the kira-base version to take, for example 26.12-1; empty takes the latest tag
BASE_VERSION ?=
FLUX_PUB ?= /etc/flux/flux.pub
KERNEL ?= build/dl/bzImage
KIRA_BASE_INITRAMFS ?= build/dl/initramfs.cpio.gz
KIRA_BASE_ROOTFS ?= build/dl/rootfs.tar.xz

# Mount point of the chroot the live medium is built in.
ROOT = /tmp/kira-installer-root

# What the live medium carries: the installer's tools, the stack the app runs on (cage, Quickshell, Qt's
# graphics drivers, fonts), networking, and the firmware for the screen, wifi, bluetooth and wired network of any
# machine it may boot on (without the GPU's firmware there is no screen at all). icu-data-full comes
# first on purpose: several Qt packages otherwise claim icu-data-en and conflict with it.
# pixman and vulkan-loader are named only because flux before 26.12-6 removed them as build-only (wlroots needs
# both, and cage then does not start); drop them once the base ships flux 26.12-6 or later.
PACKAGES = icu-data-full kira-installer-tools kira-net kira-seat kira-session-bus kira-branding \
	kira-quickshell kira-the-line-ui cage pixman vulkan-loader xkeyboard-config font-raleway kira-ttf-ibm-plex-mono font-dejavu \
	mesa mesa-egl mesa-gl mesa-gles mesa-dri-gallium linux-firmware-intel linux-firmware-i915 \
	linux-firmware-amdgpu linux-firmware-radeon linux-firmware-nvidia linux-firmware-mediatek \
	linux-firmware-rtlwifi linux-firmware-rtw88 linux-firmware-rtw89 linux-firmware-rtl_bt linux-firmware-rtl_nic \
	linux-firmware-ath10k linux-firmware-ath11k linux-firmware-ath12k linux-firmware-qca linux-firmware-brcm \
	linux-firmware-cypress

# Every way into a shell on the medium: the installer must be the only thing it offers.
REMOVE_SERVICES = getty-tty1 getty-tty2 getty-tty3 getty-tty4 getty-tty5 getty-tty6 console sshd

SOURCES = $(shell find app iso -type f)

# umount -R needs the path itself to be a mountpoint, so unmount each bind mount explicitly
UNMOUNT_CHROOT = sudo umount $(1)/dev/pts 2>/dev/null; sudo umount $(1)/dev 2>/dev/null; sudo umount $(1)/sys 2>/dev/null; sudo umount $(1)/proc 2>/dev/null; true

.PHONY: all iso clean unmount-stale qemu fetch

all: iso

iso: build/kira-installer.iso

unmount-stale:
	$(call UNMOUNT_CHROOT,$(ROOT))

clean: unmount-stale
	sudo rm -rf $(ROOT)
	sudo rm -rf build

build/:
	mkdir -p build

$(KIRA_BASE_INITRAMFS): $(KERNEL)

$(KERNEL): | build/
	set -e; mkdir -p build/dl; cd build/dl; \
	ver=$$(curl -fsSL $(CACHE)/kira-kernel/latest); \
	curl -fSL -o kernel.tar.gz $(CACHE)/kira-kernel/$$ver/kira-kernel-$$ver.tar.gz; \
	curl -fSL -o kernel.tar.gz.minisig $(CACHE)/kira-kernel/$$ver/kira-kernel-$$ver.tar.gz.minisig; \
	minisign -Vm kernel.tar.gz -p $(FLUX_PUB); \
	tar -xzf kernel.tar.gz ./boot; \
	mv boot/vmlinuz-$$ver bzImage; mv boot/initrd.img-$$ver initramfs.cpio.gz; \
	echo "kernel $$ver"

$(KIRA_BASE_ROOTFS): | build/
	set -e; mkdir -p build/dl; cd build/dl; \
	ver="$(BASE_VERSION)"; \
	[ -n "$$ver" ] || ver=$$(git ls-remote --tags $(BASE_REPO) | sed 's#.*refs/tags/v##' | grep -v '\^' | sort -V | tail -1); \
	curl -fSL -o rootfs.tar.xz $(CACHE)/kira-base/$$ver/rootfs.tar.xz; \
	curl -fSL -o rootfs.tar.xz.minisig $(CACHE)/kira-base/$$ver/rootfs.tar.xz.minisig; \
	minisign -Vm rootfs.tar.xz -p $(FLUX_PUB); \
	echo "kira-base $$ver"

fetch: $(KERNEL) $(KIRA_BASE_INITRAMFS) $(KIRA_BASE_ROOTFS)

build/kira-base.tar.xz: $(KIRA_BASE_ROOTFS) | build/
	cp $(KIRA_BASE_ROOTFS) $@

# tarball of the provisioned chroot, extracted into tmpfs at boot by kira-base's switch_root initramfs
build/live-rootfs.tar.xz: build/kira-base.tar.xz $(KIRA_BASE_INITRAMFS) $(KERNEL) $(SOURCES) | build/
	@echo "needs to run as root"
	$(call UNMOUNT_CHROOT,$(ROOT))
	sudo rm -rf $(ROOT)
	mkdir -p $(ROOT)
	tar -xJpf $(KIRA_BASE_ROOTFS) -C $(ROOT)
	set -e; \
	trap '$(call UNMOUNT_CHROOT,$(ROOT))' EXIT; \
	sudo mount --bind /proc $(ROOT)/proc; \
	sudo mount --bind /sys $(ROOT)/sys; \
	sudo mount --bind /dev $(ROOT)/dev; \
	sudo mount --bind /dev/pts $(ROOT)/dev/pts; \
	sudo cp /etc/resolv.conf $(ROOT)/etc/resolv.conf; \
	sudo chroot $(ROOT) /usr/bin/flux check; \
	sudo chroot $(ROOT) /usr/bin/flux install -y $(PACKAGES)
	sudo mkdir -p $(ROOT)/usr/share/kira-installer
	sudo cp -a app/. $(ROOT)/usr/share/kira-installer/
	sudo chmod +x $(ROOT)/usr/share/kira-installer/launch.sh $(ROOT)/usr/share/kira-installer/backend/kira-install-backend
	sudo cp -a iso/sv/kira-installer $(ROOT)/etc/sv/kira-installer
	sudo cp -a iso/sv/kira-console $(ROOT)/etc/sv/kira-console
	cd $(ROOT)/etc/sv && sudo rm -rf $(REMOVE_SERVICES)
	sudo mkdir -p $(ROOT)/installer
	sudo cp build/kira-base.tar.xz $(ROOT)/installer/kira-base.tar.xz
	sudo cp $(KERNEL) $(ROOT)/installer/bzImage
	sudo cp $(KIRA_BASE_INITRAMFS) $(ROOT)/installer/initramfs.cpio.gz
	# drop build-only packages (gcc, cmake, -dev headers, ...) pulled in above
	sudo chroot $(ROOT) /usr/bin/flux autoremove
	# the .tar.zst cache is redundant with the files already extracted onto disk
	sudo rm -rf $(ROOT)/var/cache/flux/*
	sudo tar -cJpf $(CURDIR)/build/live-rootfs.tar.xz --numeric-owner -C $(ROOT) .

build/BOOTX64.EFI: grub.cfg grub-early.cfg | build/
	grub-mkimage \
		-O x86_64-efi \
		-o build/BOOTX64.EFI \
		-c grub-early.cfg \
		-p /EFI/BOOT \
		iso9660 part_gpt part_msdos fat ext2 normal boot linux echo configfile \
		search search_fs_uuid search_fs_file search_label \
		ls cat help reboot halt

build/kira-installer.iso: build/live-rootfs.tar.xz $(KIRA_BASE_INITRAMFS) $(KERNEL) build/BOOTX64.EFI | build/
	mkdir -p build/iso-root/boot
	mkdir -p build/iso-root/EFI/BOOT
	cp $(KERNEL) build/iso-root/boot/bzImage
	cp $(KIRA_BASE_INITRAMFS) build/iso-root/boot/initramfs.cpio.gz
	cp build/live-rootfs.tar.xz build/iso-root/live-rootfs.tar.xz
	cp build/BOOTX64.EFI build/iso-root/EFI/BOOT/BOOTX64.EFI
	cp grub.cfg build/iso-root/EFI/BOOT/grub.cfg
	dd if=/dev/zero of=build/efi.img bs=1M count=4
	mformat -i build/efi.img -t 4 -h 64 -s 32 ::
	mmd -i build/efi.img ::/EFI ::/EFI/BOOT
	mcopy -i build/efi.img build/BOOTX64.EFI ::/EFI/BOOT/BOOTX64.EFI
	mcopy -i build/efi.img grub.cfg ::/EFI/BOOT/grub.cfg
	xorriso -as mkisofs \
		-o $@ \
		-R -J \
		-V "KIRA" \
		--protective-msdos-label \
		-partition_offset 16 \
		-e --interval:appended_partition_2:all:: \
		-no-emul-boot \
		-append_partition 2 0xef build/efi.img \
		build/iso-root/

qemu: build/kira-installer.iso
	qemu-system-x86_64 \
		-enable-kvm \
		-drive file=build/kira-installer.iso,format=raw,if=virtio \
		-bios /usr/share/ovmf/OVMF.fd \
		-m 2G \
		-device virtio-vga
