FROM ubuntu:22.04

LABEL org.opencontainers.image.title="CommitOS"
LABEL org.opencontainers.image.description="DevOps-ready custom Linux operating system"
LABEL org.opencontainers.image.version="1.0.0"
LABEL org.opencontainers.image.vendor="CommitOS"

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=UTC
ENV SHELL=/bin/bash
ENV DOCKER_HOST=unix:///var/run/docker.sock

RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

RUN apt-get update && apt-get upgrade -y && \
    apt-get install -y --no-install-recommends \
        ca-certificates curl wget gnupg lsb-release \
        software-properties-common apt-transport-https \
        vim nano htop net-tools iputils-ping dnsutils \
        traceroute tcpdump telnet jq unzip zip gzip tar \
        bzip2 xz-utils tree tmux screen make cmake \
        build-essential git git-lfs openssh-client \
        openssh-server sudo sysstat lsof strace ltrace \
        bash-completion python3 python3-pip python3-venv \
        python3-dev nodejs npm default-jdk maven gradle \
        sqlite3 postgresql-client mysql-client redis-tools \
        nginx apache2-utils supervisor gettext \
        docker.io docker-compose-v2 ansible \
        && rm -rf /var/lib/apt/lists/* && \
    pip3 install --no-cache-dir yq && \
    ln -sf /usr/libexec/docker/cli-plugins/docker-compose /usr/local/bin/docker-compose

COPY install-tools.sh /tmp/install-tools.sh
RUN chmod +x /tmp/install-tools.sh && /tmp/install-tools.sh

RUN printf '╔══════════════════════════════════════════════════════════╗\n\
║              ██████╗ ██████╗ ███╗   ███╗ ██████╗        ║\n\
║             ██╔════╝██╔═══██╗████╗ ████║██╔═══██╗       ║\n\
║             ██║     ██║   ██║██╔████╔██║██║   ██║       ║\n\
║             ██║     ██║   ██║██║╚██╔╝██║██║   ██║       ║\n\
║             ╚██████╗╚██████╔╝██║ ╚═╝ ██║╚██████╔╝       ║\n\
║              ╚═════╝ ╚═════╝ ╚═╝     ╚═╝ ╚═════╝        ║\n\
║                                                          ║\n\
║            DevOps Ready Operating System                 ║\n\
║                    Version 1.0.0                         ║\n\
╚══════════════════════════════════════════════════════════╝\n\
\n\
  Welcome to CommitOS - Your DevOps Hub\n\
  ==================================================\n\
  Tools Installed:\n\
    Container:     Docker, Docker-Compose, Kind\n\
    Orchestration: kubectl, Helm, K9s, Istio, ArgoCD\n\
    IaC:           Terraform, Packer, Ansible\n\
    CI/CD:         Jenkins, Atlantis\n\
    Security:      Trivy, Grype, Vault, Consul\n\
    Cloud:         AWS CLI, Azure CLI, GCP SDK, eksctl\n\
    Languages:     Python3, Node.js, Java, Go\n\
  ==================================================\n\
  User: commitos   Password: commitos\n\
  ==================================================\n\
' > /etc/motd && rm -f /etc/update-motd.d/* && chmod 644 /etc/motd

RUN echo "CommitOS" > /etc/hostname && \
    echo "127.0.0.1 localhost" > /etc/hosts && \
    echo "127.0.1.1 CommitOS" >> /etc/hosts

RUN useradd -m -s /bin/bash -G sudo,docker commitos && \
    echo "commitos:commitos" | chpasswd && \
    echo "root:commitos" | chpasswd

RUN printf 'alias k="kubectl"\nalias kgp="kubectl get pods"\nalias kgs="kubectl get svc"\nalias kgn="kubectl get nodes"\nalias kga="kubectl get all"\nalias tf="terraform"\nalias tfp="terraform plan"\nalias tfa="terraform apply"\nalias tfd="terraform destroy"\nalias dc="docker-compose"\nalias dps="docker ps"\nalias dpa="docker ps -a"\nalias dim="docker images"\nalias ans="ansible"\nalias ans-play="ansible-playbook"\nalias g="git"\nalias gs="git status"\nalias ga="git add"\nalias gc="git commit"\nalias gp="git push"\nalias gl="git log"\nalias h="helm"\nalias hls="helm list"\n' >> /etc/skel/.bash_aliases

RUN cp /etc/skel/.bash_aliases /home/commitos/ && \
    chown commitos:commitos /home/commitos/.bash_aliases && \
    printf '\nif [ -f ~/.bash_aliases ]; then\n    . ~/.bash_aliases\nfi\n' >> /home/commitos/.bashrc && \
    printf '\nif [ -f ~/.bash_aliases ]; then\n    . ~/.bash_aliases\nfi\n' >> /root/.bashrc

RUN printf '#!/bin/bash\ncat << '\''EOF'\''\n\
╔══════════════════════════════════════════════════════════╗\n\
║              ██████╗ ██████╗ ███╗   ███╗ ██████╗        ║\n\
║             ██╔════╝██╔═══██╗████╗ ████║██╔═══██╗       ║\n\
║             ██║     ██║   ██║██╔████╔██║██║   ██║       ║\n\
║             ██║     ██║   ██║██║╚██╔╝██║██║   ██║       ║\n\
║             ╚██████╗╚██████╔╝██║ ╚═╝ ██║╚██████╔╝       ║\n\
║              ╚═════╝ ╚═════╝ ╚═╝     ╚═╝ ╚═════╝        ║\n\
║                                                          ║\n\
║            DevOps Ready Operating System                 ║\n\
║                    Version 1.0.0                         ║\n\
╚══════════════════════════════════════════════════════════╝\n\
EOF\n' > /usr/local/bin/commitos-banner && chmod +x /usr/local/bin/commitos-banner

RUN printf '#!/bin/bash\n\
/usr/local/bin/commitos-banner\n\
echo ""\n\
echo "  Welcome to CommitOS - Your DevOps Hub"\n\
echo "  --------------------------------------------------"\n\
echo "  Tools installed:"\n\
echo "    Container:  Docker, Docker-Compose, Kind"\n\
echo "    Orchestration: kubectl, Helm, K9s, Istio, ArgoCD"\n\
echo "    IaC:        Terraform, Packer, Ansible"\n\
echo "    CI/CD:      Jenkins, Atlantis"\n\
echo "    Security:   Trivy, Grype, Vault, Consul"\n\
echo "    Cloud:      AWS CLI, Azure CLI, GCP SDK, eksctl"\n\
echo "    Languages:  Python3, Node.js, Java, Go"\n\
echo "  --------------------------------------------------"\n\
echo "  User: commitos   Password: commitos"\n\
echo "  Root: root       Password: commitos"\n\
echo "  --------------------------------------------------"\n\
echo "  Type 'commitos-banner' to show this banner"\n\
' > /usr/local/bin/commitos-welcome && chmod +x /usr/local/bin/commitos-welcome

RUN echo '/usr/local/bin/commitos-welcome' >> /etc/skel/.bashrc && \
    echo '/usr/local/bin/commitos-welcome' >> /home/commitos/.bashrc && \
    echo '/usr/local/bin/commitos-welcome' >> /root/.bashrc

RUN mkdir -p /var/run/sshd && \
    sed -i 's/#PermitRootLogin prohibit-password/PermitRootLogin yes/' /etc/ssh/sshd_config && \
    sed -i 's/#PasswordAuthentication yes/PasswordAuthentication yes/' /etc/ssh/sshd_config

WORKDIR /home/commitos
CMD ["/bin/bash"]
