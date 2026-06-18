#!/bin/bash
#
# CommitOS ISO Builder
# Builds a custom bootable Ubuntu-based ISO with DevOps tools
#
set -e

export LC_ALL=C
export DEBIAN_FRONTEND=noninteractive

ARCH="amd64"
SUITE="jammy"          # Ubuntu 22.04
OS_NAME="CommitOS"
OS_VERSION="1.0.0"
OUTPUT_DIR="/output"
BUILD_DIR="/tmp/commitos-iso-build"
ROOTFS_SIZE="4096"     # MB

COMMITOS_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BRANDING_DIR="$COMMITOS_DIR/branding"

bold() { echo -e "\033[1m$1\033[0m"; }
green() { echo -e "\033[32m$1\033[0m"; }
red() { echo -e "\033[31m$1\033[0m"; }

cleanup() {
    bold "Cleaning up build directory..."
    rm -rf "$BUILD_DIR"
}

trap cleanup EXIT

check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        red "Error: This script must be run as root (sudo)"
        exit 1
    fi
}

install_deps() {
    bold "Installing ISO build dependencies..."
    apt-get update
    apt-get install -y --no-install-recommends \
        live-build \
        debootstrap \
        squashfs-tools \
        xorriso \
        isolinux \
        grub-pc-bin \
        grub-efi-amd64-bin \
        grub-efi-amd64-signed \
        mtools \
        dosfstools \
        genisoimage \
        syslinux-utils \
        wget \
        ca-certificates
}

setup_build() {
    bold "Setting up build environment..."
    rm -rf "$BUILD_DIR"
    mkdir -p "$BUILD_DIR"
    cd "$BUILD_DIR"

    lb config \
        --architecture "$ARCH" \
        --distribution "$SUITE" \
        --system live \
        --mode ubuntu \
        --debian-installer false \
        --archive-areas "main universe multiverse" \
        --security true \
        --backports true \
        --bootappend-live "boot=live components quiet splash username=commitos hostname=commitos" \
        --iso-application "$OS_NAME $OS_VERSION" \
        --iso-preparer "$OS_NAME" \
        --iso-publisher "$OS_NAME" \
        --iso-volume "CommitOS-$OS_VERSION" \
        --memtest none \
        --source false \
        --binary-images iso-hybrid \
        --firmware-binary false \
        --firmware-chroot false \
        --linux-flavours "generic" \
        --keyring-packages "gpgv ubuntu-keyring" \
        --apt-secure false \
        --apt-indices none \
        --interactive false
}

create_package_lists() {
    bold "Creating CommitOS package lists..."

    mkdir -p config/package-lists

    cat > config/package-lists/commitos-core.list.chroot << 'PACKAGES'
# ==========================================
# CommitOS Core Packages
# ==========================================

# System Essentials
ubuntu-standard
casper
lupin-casper
laptop-detect
os-prober
linux-image-generic
linux-headers-generic
grub-pc
grub-efi
efibootmgr
shim-signed
plymouth
plymouth-label
plymouth-theme-ubuntu-text
gpgv
ubuntu-keyring

# Base Utilities
curl
wget
gnupg
lsb-release
software-properties-common
apt-transport-https
ca-certificates
vim
nano
htop
net-tools
iputils-ping
dnsutils
traceroute
tcpdump
telnet
jq
unzip
zip
gzip
tar
bzip2
xz-utils
tree
tmux
screen
make
cmake
build-essential
git
git-lfs
openssh-server
openssh-client
sudo
sysstat
lsof
strace
bash-completion
ufw
fail2ban

# Programming Languages
python3
python3-pip
python3-venv
python3-dev
nodejs
npm
default-jdk
default-jre
maven
gradle
golang-go
rustc
cargo

# Database Clients
sqlite3
postgresql-client
mysql-client
redis-tools

# Web Servers / Proxies
nginx
apache2-utils

# Monitoring & Observability
prometheus
grafana
prometheus-node-exporter
prometheus-alertmanager

# Networking
iperf3
nmap
netcat-openbsd
socat

# Other
gettext
poppler-utils
imagemagick
ffmpeg
PACKAGES

    cat > config/package-lists/commitos-desktop.list.chroot << 'DESKTOP'
# ==========================================
# CommitOS Desktop Environment (Optional)
# Uncomment to include a minimal desktop
# ==========================================

# xubuntu-desktop
# xfce4
# xfce4-goodies
# lightdm
# firefox
# thunderbird
DESKTOP
}

create_hooks() {
    bold "Creating CommitOS hooks..."

    mkdir -p config/hooks/live

    # Hook: Install DevOps tools from external repos
    cat > config/hooks/live/0100-install-devops-tools.hook.chroot << 'HOOKS'
#!/bin/bash
set -e

# Docker
curl -fsSL https://get.docker.com -o /tmp/get-docker.sh
sh /tmp/get-docker.sh
rm /tmp/get-docker.sh
usermod -aG docker commitos

# Docker Compose
curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose

# kubectl
KUBE_LATEST=$(curl -L -s https://dl.k8s.io/release/stable.txt)
curl -LO "https://dl.k8s.io/release/$KUBE_LATEST/bin/linux/amd64/kubectl"
chmod +x kubectl
mv kubectl /usr/local/bin/

# Helm
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# HashiCorp tools (Terraform, Packer, Vault, Consul)
curl -fsSL https://apt.releases.hashicorp.com/gpg | gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" > /etc/apt/sources.list.d/hashicorp.list
apt-get update
apt-get install -y terraform packer vault consul

# Ansible
apt-get install -y ansible

# Jenkins
wget -O /usr/share/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2023.key
echo "deb [signed-by=/usr/share/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" > /etc/apt/sources.list.d/jenkins.list
apt-get update
apt-get install -y jenkins
systemctl enable jenkins

# AWS CLI
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip"
unzip /tmp/awscliv2.zip -d /tmp
/tmp/aws/install
rm -rf /tmp/aws /tmp/awscliv2.zip

# Azure CLI
curl -sL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor -o /usr/share/keyrings/microsoft-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/microsoft-archive-keyring.gpg] https://packages.microsoft.com/repos/azure-cli/ $(lsb_release -cs) main" > /etc/apt/sources.list.d/azure-cli.list
apt-get update
apt-get install -y azure-cli

# GCP SDK
curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg | gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg
echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" > /etc/apt/sources.list.d/google-cloud-sdk.list
apt-get update
apt-get install -y google-cloud-sdk google-cloud-sdk-gke-gcloud-auth-plugin

# eksctl
wget -O /tmp/eksctl.tar.gz https://github.com/eksctl-io/eksctl/releases/latest/download/eksctl_Linux_amd64.tar.gz
tar -xzf /tmp/eksctl.tar.gz -C /usr/local/bin
rm /tmp/eksctl.tar.gz

# Python packages
pip3 install --no-cache-dir \
    ansible-lint yamllint boto3 botocore \
    requests pyyaml jinja2 pytest pytest-cov \
    flake8 black mypy pre-commit \
    docker-compose invoke

# Node.js global packages
npm install -g yarn typescript ts-node eslint prettier serverless

# Security tools
curl -sSfL https://raw.githubusercontent.com/anchore/grype/main/install.sh | sh -s -- -b /usr/local/bin
curl -sSfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin

# K9s
K9S_URL=$(curl -s https://api.github.com/repos/derailed/k9s/releases/latest | grep "browser_download_url.*Linux_amd64.tar.gz" | cut -d '"' -f 4)
curl -L "$K9S_URL" | tar -xzf - -C /usr/local/bin k9s

# ArgoCD
curl -LO https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
chmod +x argocd-linux-amd64
mv argocd-linux-amd64 /usr/local/bin/argocd

# Kustomize
curl -sL https://github.com/kubernetes-sigs/kustomize/releases/latest/download/kustomize_latest_linux_amd64.tar.gz | tar -xzf - -C /usr/local/bin
chmod +x /usr/local/bin/kustomize

# Kind
curl -Lo /usr/local/bin/kind https://github.com/kubernetes-sigs/kind/releases/latest/download/kind-linux-amd64
chmod +x /usr/local/bin/kind

# Cleanup
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/*
HOOKS
    chmod +x config/hooks/live/0100-install-devops-tools.hook.chroot

    # Hook: Apply branding
    cat > config/hooks/live/0200-commitos-branding.hook.chroot << 'BRANDING'
#!/bin/bash
set -e

# OS Release
cat > /etc/os-release << 'EOF'
PRETTY_NAME="CommitOS 1.0.0"
NAME="CommitOS"
VERSION_ID="1.0.0"
VERSION="1.0.0 (DevOps Edition)"
VERSION_CODENAME=commitos
ID=commitos
ID_LIKE=ubuntu
HOME_URL="https://commitos.dev"
SUPPORT_URL="https://commitos.dev/support"
BUG_REPORT_URL="https://commitos.dev/bugs"
LOGO=commitos
EOF

# Hostname
echo "commitos" > /etc/hostname
cat > /etc/hosts << 'EOF'
127.0.0.1 localhost
127.0.1.1 commitos

::1     ip6-localhost ip6-loopback
fe00::0 ip6-localnet
ff00::0 ip6-mcastprefix
ff02::1 ip6-allnodes
ff02::2 ip6-allrouters
EOF

# MOTD
cat > /etc/motd << 'MOTD'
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

Welcome to CommitOS!
Type 'commitos-help' for available commands.
MOTD
chmod 644 /etc/motd

# Disable dynamic MOTD
chmod -x /etc/update-motd.d/* 2>/dev/null || true

# Create user
useradd -m -s /bin/bash -G sudo,docker commitos
echo "commitos:commitos" | chpasswd
echo "root:commitos" | chpasswd

# Bash aliases
cat > /home/commitos/.bash_aliases << 'ALIASES'
alias k='kubectl'
alias kgp='kubectl get pods'
alias kgs='kubectl get svc'
alias kgn='kubectl get nodes'
alias kga='kubectl get all'
alias tf='terraform'
alias tfp='terraform plan'
alias tfa='terraform apply'
alias tfd='terraform destroy'
alias dc='docker-compose'
alias dps='docker ps'
alias dpa='docker ps -a'
alias dim='docker images'
alias ans='ansible'
alias ans-play='ansible-playbook'
alias g='git'
alias gs='git status'
alias ga='git add'
alias gc='git commit'
alias gp='git push'
alias gl='git log --oneline --graph'
alias h='helm'
alias hls='helm list'
alias kgns='kubectl get namespaces'
alias kctx='kubectl config current-context'
alias klogs='kubectl logs'
alias kexec='kubectl exec -it'
ALIASES
chown commitos:commitos /home/commitos/.bash_aliases
echo -e "\nif [ -f ~/.bash_aliases ]; then\n    . ~/.bash_aliases\nfi\n" >> /home/commitos/.bashrc
echo -e "\nif [ -f ~/.bash_aliases ]; then\n    . ~/.bash_aliases\nfi\n" >> /root/.bashrc

cat > /usr/local/bin/commitos-help << 'HELP'
#!/bin/bash
cat << 'EOF'
CommitOS Help
=============
Services:
  systemctl start/stop/status jenkins

Tools:
  docker, kubectl, helm, terraform, packer, vault, consul
  ansible, jenkins, aws, az, gcloud, eksctl
  k9s, argocd, kind, kustomize, trivy, grype

Aliases:
  k, kgp, kgs, kgn, kga - kubectl aliases
  tf, tfp, tfa, tfd      - terraform aliases
  g, gs, ga, gc, gp, gl  - git aliases
  h, hls                  - helm aliases
  dps, dpa, dim           - docker aliases

Quick Start:
  docker run hello-world
  kubectl version --client
  terraform version
  ansible --version
EOF
HELP
chmod +x /usr/local/bin/commitos-help

echo '/usr/local/bin/commitos-help' >> /home/commitos/.bashrc

# Plymouth theme
mkdir -p /usr/share/plymouth/themes/commitos
cat > /usr/share/plymouth/themes/commitos/commitos.plymouth << 'PLYMOUTH'
[Plymouth Theme]
Name=CommitOS
Description=CommitOS DevOps Theme
ModuleName=script
[script]
ImageDir=/usr/share/plymouth/themes/commitos
ScriptFile=/usr/share/plymouth/themes/commitos/commitos.script
PLYMOUTH

# GRUB customization
sed -i 's/GRUB_TIMEOUT=.*/GRUB_TIMEOUT=5/' /etc/default/grub
sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT=.*/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"/' /etc/default/grub
echo 'GRUB_DISTRIBUTOR="CommitOS"' >> /etc/default/grub
update-grub

# Plymouth theme
cat > /etc/alternatives/default.plymouth << 'ALT'
/usr/share/plymouth/themes/commitos/commitos.plymouth
ALT
PLYMOUTH_THEME=$(readlink -f /etc/alternatives/default.plymouth 2>/dev/null || echo "")

# SSH configuration
sed -i 's/#PermitRootLogin prohibit-password/PermitRootLogin yes/' /etc/ssh/sshd_config
sed -i 's/#PasswordAuthentication yes/PasswordAuthentication yes/' /etc/ssh/sshd_config

# Cleanup
apt-get autoremove -y
apt-get clean
rm -rf /tmp/*
BRANDING
    chmod +x config/hooks/live/0200-commitos-branding.hook.chroot

    # Hook: Cleanup
    cat > config/hooks/live/9999-cleanup.hook.chroot << 'CLEANUP'
#!/bin/bash
set -e

apt-get autoremove -y
apt-get autoclean -y
apt-get clean

rm -rf /var/log/*.log
rm -rf /var/log/apt/*.log
rm -rf /var/cache/apt/archives/*.deb
rm -rf /root/.cache
rm -rf /home/commitos/.cache
rm -rf /tmp/*
CLEANUP
    chmod +x config/hooks/live/9999-cleanup.hook.chroot
}

include_wallpaper() {
    bold "Including CommitOS wallpaper..."
    mkdir -p config/includes.chroot/usr/share/backgrounds/commitos
    cp "$COMMITOS_DIR/branding/wp1.png" config/includes.chroot/usr/share/backgrounds/commitos/commitos-wallpaper.png
}

create_preseed() {
    bold "Creating preseed configuration..."
    mkdir -p config/includes.chroot/var/lib/live/config

    cat > config/includes.chroot/var/lib/live/config/commitos-settings << 'SETTINGS'
#!/bin/sh
set -e

echo "Applying CommitOS settings..."
SETTINGS
    chmod +x config/includes.chroot/var/lib/live/config/commitos-settings
}

build_iso() {
    bold "Building CommitOS ISO..."
    cd "$BUILD_DIR"

    if lb build 2>&1 | tee build.log; then
        green "ISO build successful!"
        local iso_file=$(ls *.iso 2>/dev/null | head -1)
        if [ -n "$iso_file" ]; then
            mkdir -p "$COMMITOS_DIR/releases"
            cp "$iso_file" "$COMMITOS_DIR/releases/"
            green "ISO saved to: $COMMITOS_DIR/releases/$iso_file"
            ls -lh "$COMMITOS_DIR/releases/$iso_file"
        fi
    else
        red "ISO build failed. Check build.log for details."
        exit 1
    fi
}

main() {
    echo ""
    bold "  CommitOS ISO Builder v$OS_VERSION"
    bold "  =========================================="
    echo ""

    check_root
    install_deps
    setup_build
    create_package_lists
    create_hooks
    include_wallpaper
    create_preseed
    build_iso

    echo ""
    green "  Build complete! ISO is in $COMMITOS_DIR/releases/"
    echo ""
}

main "$@"
