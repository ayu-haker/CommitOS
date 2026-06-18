#!/bin/bash
#
# CommitOS Manual ISO Builder
# Builds a custom bootable Ubuntu-based ISO with DevOps tools
# Uses debootstrap directly (bypasses live-build compatibility issues)
#
set -eo pipefail

export LC_ALL=C
export DEBIAN_FRONTEND=noninteractive

ARCH="amd64"
SUITE="jammy"
OS_NAME="CommitOS"
OS_VERSION="1.0.0"

COMMITOS_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BRANDING_DIR="$COMMITOS_DIR/branding"
ROOTFS_DIR="/var/lib/commitos-build/rootfs"
ISO_DIR="/var/lib/commitos-build/iso"
OUTPUT_DIR="$COMMITOS_DIR/releases"

MIRROR="http://archive.ubuntu.com/ubuntu"

bold() { echo -e "\033[1m$1\033[0m"; }
green() { echo -e "\033[32m$1\033[0m"; }
red() { echo -e "\033[31m$1\033[0m"; }

check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        red "Error: Must run as root (sudo)"
        exit 1
    fi
}

cleanup() {
    bold "Cleaning up..."
    umount -f "$ROOTFS_DIR/dev" 2>/dev/null || true
    umount -f "$ROOTFS_DIR/proc" 2>/dev/null || true
    umount -f "$ROOTFS_DIR/sys" 2>/dev/null || true
}
cleanup_fail() {
    bold "Build failed! Artifacts preserved at:"
    echo "  Rootfs: $ROOTFS_DIR"
    echo "  ISO dir: $ISO_DIR"
    cleanup
}

install_deps() {
    bold "Installing dependencies..."
    apt-get update
    apt-get install -y --no-install-recommends \
        debootstrap squashfs-tools xorriso isolinux \
        grub-pc-bin grub-efi-amd64-bin grub-efi-amd64-signed \
        mtools dosfstools genisoimage syslinux-utils \
        cpio gdisk
}

bootstrap() {
    bold "Bootstrapping Ubuntu $SUITE base system..."
    # Unmount any leftover mounts from previous failed builds
    umount -f "$ROOTFS_DIR/dev" 2>/dev/null || true
    umount -f "$ROOTFS_DIR/proc" 2>/dev/null || true
    umount -f "$ROOTFS_DIR/sys" 2>/dev/null || true
    rm -rf "$ROOTFS_DIR" 2>/dev/null || true
    mkdir -p "$ROOTFS_DIR"

    debootstrap --arch=$ARCH \
        --include=ca-certificates,curl,wget,gnupg,lsb-release \
        $SUITE "$ROOTFS_DIR" $MIRROR

    # Fix /dev inside chroot
    mkdir -p "$ROOTFS_DIR/dev"
    mknod -m 666 "$ROOTFS_DIR/dev/null" c 1 3 2>/dev/null || true
    mknod -m 666 "$ROOTFS_DIR/dev/zero" c 1 5 2>/dev/null || true
    mknod -m 666 "$ROOTFS_DIR/dev/random" c 1 8 2>/dev/null || true
    mknod -m 444 "$ROOTFS_DIR/dev/urandom" c 1 9 2>/dev/null || true
    chmod 666 "$ROOTFS_DIR/dev/null" 2>/dev/null || true
}

chroot_run() {
    chroot "$ROOTFS_DIR" /bin/bash -c "$1"
}

configure_chroot() {
    bold "Configuring chroot environment..."

    # Mount virtual filesystems
    mount --bind /dev "$ROOTFS_DIR/dev"
    mount -t proc none "$ROOTFS_DIR/proc"
    mount -t sysfs none "$ROOTFS_DIR/sys"

    # Fix resolv.conf
    echo "nameserver 8.8.8.8" > "$ROOTFS_DIR/etc/resolv.conf"
    echo "nameserver 8.8.4.4" >> "$ROOTFS_DIR/etc/resolv.conf"

    # Set hostname
    echo "commitos" > "$ROOTFS_DIR/etc/hostname"

    # Set up sources.list
    cat > "$ROOTFS_DIR/etc/apt/sources.list" << SOURCES
deb $MIRROR $SUITE main universe multiverse
deb $MIRROR $SUITE-updates main universe multiverse
deb http://security.ubuntu.com/ubuntu $SUITE-security main universe multiverse
SOURCES

    chroot_run "apt-get update -o Acquire::AllowInsecureRepositories=true -o Acquire::AllowDowngradeToInsecureRepositories=true 2>/dev/null || apt-get update 2>/dev/null || true"
}

install_packages() {
    bold "Installing core packages (this will take a while)..."

    chroot_run "
        apt-get install -y --no-install-recommends 2>/dev/null || true
    " 2>/dev/null || true

    # Split into smaller batches to avoid timeouts
    bold "Batch 1/6: System essentials..."
    chroot_run "DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        linux-image-generic linux-headers-generic \
        casper os-prober plymouth plymouth-label \
        vim nano htop net-tools iputils-ping dnsutils traceroute tcpdump \
        curl wget gnupg lsb-release software-properties-common apt-transport-https \
        2>&1 | tail -10" || true

    # Verify kernel was installed
    chroot_run "ls /boot/vmlinuz-*generic >/dev/null 2>&1" || { red "Kernel not installed - aborting"; exit 1; }

    bold "Batch 2/6: Development tools..."
    chroot_run "DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential git git-lfs make cmake gcc g++ \
        python3 python3-pip python3-venv python3-dev nodejs npm \
        default-jdk default-jre maven gradle golang-go \
        sqlite3 postgresql-client mysql-client redis-tools \
        2>&1 | tail -3" || true

    bold "Batch 3/6: DevOps tools (apt)..."
    chroot_run "DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        docker.io docker-compose-v2 ansible jq unzip zip gzip tar bzip2 tree \
        tmux screen openssh-server openssh-client sudo sysstat lsof strace \
        bash-completion nginx apache2-utils supervisor gettext \
        2>&1 | tail -3" || true

    bold "Batch 4/6: DevOps tools (external repos)..."
    # Docker compose link
    chroot_run "ln -sf /usr/libexec/docker/cli-plugins/docker-compose /usr/local/bin/docker-compose 2>/dev/null || true"

    # HashiCorp
    chroot_run "
        curl -fsSL https://apt.releases.hashicorp.com/gpg -o /tmp/hashicorp.gpg 2>/dev/null
        gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg /tmp/hashicorp.gpg 2>/dev/null
        echo 'deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com \$(lsb_release -cs) main' > /etc/apt/sources.list.d/hashicorp.list
        apt-get update 2>/dev/null | tail -1
        DEBIAN_FRONTEND=noninteractive apt-get install -y terraform packer vault consul 2>&1 | tail -3
    " || true

    # kubectl
    chroot_run "
        curl -LO \"https://dl.k8s.io/release/\$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl\" 2>/dev/null
        chmod +x kubectl && mv kubectl /usr/local/bin/
    " || true

    # Helm
    chroot_run "
        curl -fsSL https://get.helm.sh/helm-v3.17.2-linux-amd64.tar.gz -o /tmp/helm.tar.gz 2>/dev/null
        tar -xzf /tmp/helm.tar.gz -C /tmp 2>/dev/null
        mv /tmp/linux-amd64/helm /usr/local/bin/helm 2>/dev/null
        rm -rf /tmp/helm.tar.gz /tmp/linux-amd64 2>/dev/null
    " || true

    # AWS CLI
    chroot_run "
        curl 'https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip' -o /tmp/awscliv2.zip 2>/dev/null
        unzip -q /tmp/awscliv2.zip -d /tmp 2>/dev/null
        /tmp/aws/install 2>/dev/null
        rm -rf /tmp/aws /tmp/awscliv2.zip 2>/dev/null
    " || true

    # Azure CLI
    chroot_run "
        curl -sL https://packages.microsoft.com/keys/microsoft.asc -o /tmp/microsoft.asc 2>/dev/null
        gpg --dearmor -o /usr/share/keyrings/microsoft-archive-keyring.gpg /tmp/microsoft.asc 2>/dev/null
        echo 'deb [signed-by=/usr/share/keyrings/microsoft-archive-keyring.gpg] https://packages.microsoft.com/repos/azure-cli/ \$(lsb_release -cs) main' > /etc/apt/sources.list.d/azure-cli.list
        apt-get update 2>/dev/null | tail -1
        DEBIAN_FRONTEND=noninteractive apt-get install -y azure-cli 2>&1 | tail -3
    " || true

    # GCP SDK
    chroot_run "
        curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg -o /tmp/cloud.gpg 2>/dev/null
        gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg /tmp/cloud.gpg 2>/dev/null
        echo 'deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main' > /etc/apt/sources.list.d/google-cloud-sdk.list
        apt-get update 2>/dev/null | tail -1
        DEBIAN_FRONTEND=noninteractive apt-get install -y google-cloud-sdk 2>&1 | tail -3
    " || true

    # Popular tools (non-blocking)
    bold "Batch 5/6: Additional tools..."
    chroot_run "
        curl -sL https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize/v5.5.0/kustomize_v5.5.0_linux_amd64.tar.gz -o /tmp/kustomize.tar.gz 2>/dev/null
        tar -xzf /tmp/kustomize.tar.gz -C /usr/local/bin 2>/dev/null
        chmod +x /usr/local/bin/kustomize 2>/dev/null

        curl -Lo /usr/local/bin/kind https://github.com/kubernetes-sigs/kind/releases/latest/download/kind-linux-amd64 2>/dev/null
        chmod +x /usr/local/bin/kind 2>/dev/null

        curl -fsSL https://github.com/derailed/k9s/releases/download/v0.40.8/k9s_Linux_amd64.tar.gz -o /tmp/k9s.tar.gz 2>/dev/null
        tar -xzf /tmp/k9s.tar.gz -C /usr/local/bin k9s 2>/dev/null

        curl -LO https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64 2>/dev/null
        chmod +x argocd-linux-amd64 2>/dev/null
        mv argocd-linux-amd64 /usr/local/bin/argocd 2>/dev/null

        pip3 install --no-cache-dir yq 2>/dev/null || true
    " || true

    bold "Batch 6/6: Python/Node packages..."
    chroot_run "
        pip3 install --no-cache-dir ansible-lint yamllint boto3 botocore requests pyyaml jinja2 pytest pytest-cov flake8 black mypy 2>/dev/null || true
        npm install -g yarn typescript ts-node eslint prettier serverless 2>/dev/null || true
    " || true

    bold "Cleaning up package cache..."
    chroot_run "apt-get clean 2>/dev/null; rm -rf /var/lib/apt/lists/* /tmp/* 2>/dev/null" || true

    # Regenerate initrd to ensure casper/live-boot hooks are included
    bold "Regenerating initrd with casper support..."
    chroot_run "update-initramfs -u -k all 2>&1" || true

    # Check that the initrd contains casper/live support
    bold "Verifying initrd has live-boot support..."
    INITRD_CHECK=$(ls "$ROOTFS_DIR/boot/initrd.img-"*generic 2>/dev/null | sort -V | tail -1)
    if [ -n "$INITRD_CHECK" ]; then
        if gunzip -c "$INITRD_CHECK" 2>/dev/null | strings | grep -q "casper" 2>/dev/null; then
            green "Initrd has casper support"
        else
            bold "Warning: casper not found in initrd (may still work with live-boot)"
            # Try alternative check
            if gunzip -c "$INITRD_CHECK" 2>/dev/null | strings | grep -q "live-boot" 2>/dev/null; then
                green "Initrd has live-boot support"
            else
                bold "Warning: initrd may lack live-boot hooks"
                bold "Installing live-boot package..."
                chroot_run "DEBIAN_FRONTEND=noninteractive apt-get install -y live-boot live-boot-initramfs-tools 2>&1 | tail -3" || true
                chroot_run "update-initramfs -u -k all 2>&1" || true
            fi
        fi
    fi
}

setup_branding() {
    bold "Applying CommitOS branding..."

    # OS Release
    cat > "$ROOTFS_DIR/etc/os-release" << 'EOF'
PRETTY_NAME="CommitOS 1.0.0"
NAME="CommitOS"
VERSION_ID="1.0.0"
VERSION="1.0.0 (DevOps Edition)"
VERSION_CODENAME=commitos
ID=commitos
ID_LIKE=ubuntu
HOME_URL="https://commitos.dev"
EOF

    # Hosts
    cat > "$ROOTFS_DIR/etc/hosts" << 'EOF'
127.0.0.1 localhost
127.0.1.1 commitos
::1     ip6-localhost ip6-loopback
ff02::1 ip6-allnodes
ff02::2 ip6-allrouters
EOF

    # MOTD
    cat > "$ROOTFS_DIR/etc/motd" << 'MOTD'

╔══════════════════════════════════════════════════════════╗
║              ██████╗ ██████╗ ███╗   ███╗ ██████╗        ║
║             ██╔════╝██╔═══██╗████╗ ████║██╔═══██╗       ║
║             ██║     ██║   ██║██╔████╔██║██║   ██║       ║
║             ██║     ██║   ██║██║╚██╔╝██║██║   ██║       ║
║             ╚██████╗╚██████╔╝██║ ╚═╝ ██║╚██████╔╝       ║
║              ╚═════╝ ╚═════╝ ╚═╝     ╚═╝ ╚═════╝        ║
║                                                          ║
║            DevOps Ready Operating System                 ║
║                    Version 1.0.0                         ║
╚══════════════════════════════════════════════════════════╝

Welcome to CommitOS - DevOps Ready OS
MOTD
    chmod 644 "$ROOTFS_DIR/etc/motd"

    # User
    chroot_run "useradd -m -s /bin/bash -G sudo,docker commitos 2>/dev/null; echo 'commitos:commitos' | chpasswd; echo 'root:commitos' | chpasswd"

    # Wallpaper
    mkdir -p "$ROOTFS_DIR/usr/share/backgrounds/commitos"
    if [ -f "$BRANDING_DIR/wp1.png" ]; then
        cp "$BRANDING_DIR/wp1.png" "$ROOTFS_DIR/usr/share/backgrounds/commitos/commitos-wallpaper.png"
    fi

    # SSH
    chroot_run "
        sed -i 's/#PermitRootLogin prohibit-password/PermitRootLogin yes/' /etc/ssh/sshd_config
        sed -i 's/#PasswordAuthentication yes/PasswordAuthentication yes/' /etc/ssh/sshd_config
    " || true

    echo "CommitOS branding applied."
}

create_iso() {
    bold "Creating ISO image..."

    mkdir -p "$ISO_DIR"/{live,isolinux,boot/grub}

    # Unmount virtual filesystems before squashing (prevents /proc hang)
    umount -f "$ROOTFS_DIR/proc" 2>/dev/null || true
    umount -f "$ROOTFS_DIR/dev" 2>/dev/null || true
    umount -f "$ROOTFS_DIR/sys" 2>/dev/null || true

    # Create squashfs
    bold "Creating squashfs filesystem..."
    if ! mksquashfs "$ROOTFS_DIR" "$ISO_DIR/live/filesystem.squashfs" \
        -comp gzip -b 524288 -noappend -e proc dev sys; then
        red "Error: mksquashfs failed!"
        exit 1
    fi

    # Verify squashfs integrity
    bold "Verifying squashfs integrity..."
    if ! unsquashfs -s "$ISO_DIR/live/filesystem.squashfs" >/dev/null 2>&1; then
        red "Error: Squashfs filesystem is corrupted!"
        exit 1
    fi
    green "Squashfs verified OK ($(du -h "$ISO_DIR/live/filesystem.squashfs" | cut -f1))"

    # Copy kernel and initrd
    KERNEL=$(ls "$ROOTFS_DIR/boot/vmlinuz-"*generic | sort -V | tail -1)
    INITRD=$(ls "$ROOTFS_DIR/boot/initrd.img-"*generic | sort -V | tail -1)

    if [ -n "$KERNEL" ] && [ -n "$INITRD" ]; then
        cp "$KERNEL" "$ISO_DIR/live/vmlinuz"
        cp "$INITRD" "$ISO_DIR/live/initrd.img"
    else
        red "Kernel or initrd not found!"
        exit 1
    fi

    # Create GRUB config
    cat > "$ISO_DIR/boot/grub/grub.cfg" << 'GRUB'
set default="0"
set timeout=10

insmod all_video
insmod gfxterm
insmod png
insmod gfxmenu

loadfont /boot/grub/fonts/unicode.pf2
set gfxmode=1024x768
set gfxpayload=keep
terminal_output gfxterm

menuentry "CommitOS 1.0.0 (DevOps Edition)" {
    linux /live/vmlinuz boot=live components quiet splash username=commitos hostname=commitos
    initrd /live/initrd.img
}

menuentry "CommitOS - Safe Mode" {
    linux /live/vmlinuz boot=live components noapic noacpi nosplash irqpoll nomodeset
    initrd /live/initrd.img
}

menuentry "Check Disk for Defects" {
    linux /live/vmlinuz boot=live components integrity-check
    initrd /live/initrd.img
}

menuentry "Boot from first hard disk" {
    insmod chain
    insmod ntfs
    insmod ext2
    set root=(hd0)
    chainloader +1
}
GRUB

    # Copy GRUB files
    cp /usr/lib/grub/x86_64-efi/*.mod "$ISO_DIR/boot/grub/" 2>/dev/null || true
    cp /usr/share/grub/unicode.pf2 "$ISO_DIR/boot/grub/" 2>/dev/null || true

    # Create EFI image
    grub-mkrescue --output="$OUTPUT_DIR/commitos-$OS_VERSION.iso" "$ISO_DIR" 2>&1 | tail -5

    if [ -f "$OUTPUT_DIR/commitos-$OS_VERSION.iso" ]; then
        green "ISO created: $OUTPUT_DIR/commitos-$OS_VERSION.iso"
        ls -lh "$OUTPUT_DIR/commitos-$OS_VERSION.iso"
    else
        red "ISO creation failed!"
        exit 1
    fi
}

main() {
    trap cleanup_fail ERR
    trap cleanup EXIT

    bold "  CommitOS Manual ISO Builder v$OS_VERSION"
    bold "  =========================================="
    echo ""

    check_root
    install_deps
    bootstrap
    configure_chroot
    install_packages
    setup_branding
    create_iso

    green "Build complete!"
}

main "$@"
