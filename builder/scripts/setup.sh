#!/bin/sh -e
# UFI001B Debian small-server setup (runs inside the arm64 chroot)

export DEBIAN_FRONTEND=noninteractive
export DEBCONF_NONINTERACTIVE_SEEN=true

# locales (packages are installed by mmdebstrap --include)
sed -i 's/^# en_US.UTF-8/en_US.UTF-8/; s/^# zh_CN.UTF-8/zh_CN.UTF-8/' /etc/locale.gen
locale-gen

# --- timezone / locale ---
ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
echo "Asia/Shanghai" > /etc/timezone

# --- users: debian/ufi001b, forced password change on first login ---
passwd -l root
echo 'debian:ufi001b::::/home/debian:/bin/bash' | newusers
usermod -aG sudo,dialout,netdev debian
chage -d 0 debian
echo 'debian ALL=(ALL:ALL) ALL' > /etc/sudoers.d/debian
chmod 0440 /etc/sudoers.d/debian

# --- SSH: key-friendly, no root login ---
sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config
systemctl enable ssh

# --- ZRAM: 512MB compressed swap (device has 512MB RAM) ---
mkdir -p /etc/systemd
cat > /etc/systemd/zram-generator.conf << 'EOF'
[zram0]
zram-size = 512
compression-algorithm = zstd
swap-priority = 100
EOF

# --- sysctl: forwarding for sharing 4G, zram-friendly, BBR if available ---
cat > /etc/sysctl.d/99-ufi001b.conf << 'EOF'
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
vm.swappiness = 100
vm.vfs_cache_pressure = 50
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
EOF
echo tcp_bbr > /etc/modules-load.d/bbr.conf

# --- journal: keep RAM/disk use low on 4GB eMMC ---
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/ufi001b.conf << 'EOF'
[Journal]
Storage=persistent
SystemMaxUse=64M
RuntimeMaxUse=32M
EOF

# --- enable core services ---
systemctl enable ModemManager NetworkManager systemd-timesyncd || true
systemctl enable rmtfs qrtr-ns 2>/dev/null || true

# --- first-boot rootfs grow (expand partition+fs to full eMMC, once) ---
cat > /usr/local/sbin/ufi001b-grow-rootfs.sh << 'EOF'
#!/bin/sh
set -e
DEV=/dev/mmcblk0
PART=14
# grow partition 14 to fill the disk, then the filesystem
echo ", +" | sfdisk --force -N ${PART} ${DEV} || true
partprobe ${DEV} || true
resize2fs ${DEV}p${PART} || true
touch /var/lib/ufi001b-grow-done
EOF
chmod +x /usr/local/sbin/ufi001b-grow-rootfs.sh
cat > /etc/systemd/system/ufi001b-grow-rootfs.service << 'EOF'
[Unit]
Description=Grow rootfs to fill eMMC (first boot only)
ConditionPathExists=!/var/lib/ufi001b-grow-done
After=local-fs.target
Before=ssh.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/ufi001b-grow-rootfs.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
systemctl enable ufi001b-grow-rootfs

# --- optional Docker installer (not preinstalled: 512MB RAM is tight) ---
cat > /usr/local/bin/install-docker.sh << 'EOF'
#!/bin/sh
# Install Docker CE (arm64). Note: with 512MB RAM, run only small containers.
set -e
apt-get update
apt-get install -y ca-certificates curl
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=arm64 signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian trixie stable" > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
systemctl enable --now docker
echo "Docker installed. Try: docker run --rm hello-world"
EOF
chmod +x /usr/local/bin/install-docker.sh

# --- MOTD ---
cat > /etc/motd << 'EOF'
UFI001B Debian server (MSM8916, 512MB RAM)
- USB net: 192.168.42.1   Wi-Fi AP: UFI001B / ufi001b123 (192.168.4.1)
- LTE: set APN with: nmcli c modify lte gsm.apn <your-apn> && nmcli c up lte
- Check modem: mmcli -L ; mmcli -m 0
- Optional Docker: sudo install-docker.sh
EOF

# --- machine-id: regenerate per device on first boot ---
rm -f /etc/machine-id /var/lib/dbus/machine-id
touch /etc/machine-id
