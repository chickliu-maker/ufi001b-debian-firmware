#!/bin/sh -e
# Host-side rootfs configuration after mmdebstrap (kernel, services, NM, fstab)
CHROOT=${CHROOT=$(pwd)/rootfs}
HOST_NAME=${HOST_NAME=ufi001b}

echo ${HOST_NAME} > ${CHROOT}/etc/hostname

# setup systemd services
cp -a configs/system/* ${CHROOT}/etc/systemd/system

cp -a scripts/msm-firmware-loader.sh ${CHROOT}/usr/sbin

# setup NetworkManager
cp configs/*.nmconnection ${CHROOT}/etc/NetworkManager/system-connections
chmod 0600 ${CHROOT}/etc/NetworkManager/system-connections/*
sed -i '/\[main\]/a dns=dnsmasq' ${CHROOT}/etc/NetworkManager/NetworkManager.conf

# enable autoconnect for usb0
cat << EOF > ${CHROOT}/etc/udev/rules.d/99-nm-usb0.rules
SUBSYSTEM=="net", ACTION=="add|change|move", ENV{DEVTYPE}=="gadget", ENV{NM_UNMANAGED}="0"
EOF

# install kernel
wget -O - https://mirror.postmarketos.org/postmarketos/v25.12/aarch64/linux-postmarketos-qcom-msm8916-6.12.1-r2.apk \
    | tar xkzf - -C ${CHROOT} --exclude=.PKGINFO --exclude=.SIGN* 2>/dev/null

mkdir -p ${CHROOT}/boot/extlinux
cp configs/extlinux.conf ${CHROOT}/boot/extlinux

# keep only msm8916 dtbs (boot partition is 64MB)
find ${CHROOT}/boot/dtbs/qcom -name '*.dtb' ! -name 'msm8916*' ! -name 'apq8016*' -delete
# copy custom dtb's
cp dtbs/* ${CHROOT}/boot/dtbs/qcom

# create missing directory
mkdir -p ${CHROOT}/lib/firmware/msm-firmware-loader

# update fstab
printf "PARTUUID=a7ab80e8-e9d1-e8cd-f157-93f69b1d141e\t/\text4\tdefaults,noatime\t0 1\nPARTUUID=80780b1d-0fe1-27d3-23e4-9244e62f8c46\t/boot\text2\tdefaults,noatime\t0 2\ntmpfs\t/tmp\ttmpfs\tdefaults,noatime,nosuid,size=128M\t0 0\n" > ${CHROOT}/etc/fstab
