#!/bin/sh -e

CHROOT=${CHROOT=$(pwd)/rootfs}
RELEASE=${RELEASE=trixie}
HOST_NAME=${HOST_NAME=ufi001b}

mkdir -p ${CHROOT} && find ${CHROOT} -mindepth 1 -delete

debootstrap --foreign --arch arm64 \
    --keyring /usr/share/keyrings/debian-archive-keyring.gpg ${RELEASE} ${CHROOT}

cp $(which qemu-aarch64-static) ${CHROOT}/usr/bin

# --- chroot environment for restricted containers ---
# Whole-directory bind mounts of /dev and sysfs are blocked here, so bind
# individual device nodes instead. DNS/proxy config is copied in for the
# build only and removed before packaging.
mkdir -p ${CHROOT}/dev/pts ${CHROOT}/proc ${CHROOT}/sys ${CHROOT}/run
mount -t proc proc ${CHROOT}/proc/
for d in null zero full random urandom tty; do
    touch ${CHROOT}/dev/$d
    mount --bind /dev/$d ${CHROOT}/dev/$d
done
mount --bind /dev/pts ${CHROOT}/dev/pts
ln -sf pts/ptmx ${CHROOT}/dev/ptmx
cp /etc/resolv.conf ${CHROOT}/etc/resolv.conf
cp /etc/hosts ${CHROOT}/etc/hosts
if [ -n "${http_proxy:-}" ]; then
    printf 'Acquire::http::Proxy "%s";\nAcquire::https::Proxy "%s";\n' \
        "${http_proxy}" "${https_proxy:-$http_proxy}" \
        > ${CHROOT}/etc/apt/apt.conf.d/99buildproxy
fi

cleanup_mounts() {
    umount ${CHROOT}/dev/pts 2>/dev/null || true
    for d in null zero full random urandom tty; do
        umount ${CHROOT}/dev/$d 2>/dev/null || true
    done
    umount ${CHROOT}/proc 2>/dev/null || true
}
trap cleanup_mounts EXIT

chroot ${CHROOT} qemu-aarch64-static /bin/bash /debootstrap/debootstrap --second-stage

cat << EOF > ${CHROOT}/etc/apt/sources.list
deb http://deb.debian.org/debian ${RELEASE} main contrib non-free-firmware
deb http://deb.debian.org/debian-security/ ${RELEASE}-security main contrib non-free-firmware
deb http://deb.debian.org/debian ${RELEASE}-updates main contrib non-free-firmware
EOF

cp scripts/setup.sh ${CHROOT}
chroot ${CHROOT} qemu-aarch64-static /bin/sh -c /setup.sh

# --- remove build-only network config (must not ship in the firmware) ---
rm -f ${CHROOT}/etc/apt/apt.conf.d/99buildproxy
: > ${CHROOT}/etc/resolv.conf
printf "127.0.0.1 localhost\n127.0.1.1 ${HOST_NAME}\n::1 localhost ip6-localhost ip6-loopback\n" > ${CHROOT}/etc/hosts

cleanup_mounts
trap - EXIT

rm -f ${CHROOT}/setup.sh
echo -n > ${CHROOT}/root/.bash_history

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

# backup rootfs
tar cpzf rootfs.tgz --exclude="usr/bin/qemu-aarch64-static" -C rootfs .
