#!/bin/sh -e
# UFI001B variant: build images with mke2fs -d (no loop mounts, which are
# unavailable in this container). CHROOT must be on tmpfs so file ownership
# is preserved (btrfs refuses chown in this user namespace).

CHROOT=${CHROOT=$(pwd)/rootfs}

rm -f rootfs.raw boot.raw
mkdir -p files

# install gt (USB gadget tools) into the rootfs
cp -a dist/* ${CHROOT}/

# build-only artifacts must not ship
rm -f ${CHROOT}/usr/bin/qemu-aarch64-static ${CHROOT}/root/.bash_history

# --- boot image (ext2, 64MB): kernel + dtbs + extlinux at image root ---
BOOTSTAGE=$(mktemp -d)
cp -a ${CHROOT}/boot/vmlinuz ${CHROOT}/boot/dtbs ${CHROOT}/boot/extlinux ${BOOTSTAGE}/
truncate -s 67108864 boot.raw
mke2fs -q -t ext2 -F -d ${BOOTSTAGE} boot.raw
rm -rf ${BOOTSTAGE}

# --- rootfs image (ext4): /boot stays an empty mountpoint ---
mv ${CHROOT}/boot ${CHROOT}/boot.real
mkdir ${CHROOT}/boot
truncate -s 3500000000 rootfs.raw
mke2fs -q -t ext4 -F -d ${CHROOT} rootfs.raw
rmdir ${CHROOT}/boot
mv ${CHROOT}/boot.real ${CHROOT}/boot

# create sparse android images
img2simg rootfs.raw files/rootfs.bin
img2simg boot.raw files/boot.bin

ls -lh files/
