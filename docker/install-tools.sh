#!/bin/bash
set +e

cat > /etc/apt/sources.list.d/mongodb-org-7.0.list << 'EOF'
deb [signed-by=/usr/share/keyrings/mongodb-server-7.0.gpg] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse
EOF

retry curl -fsSL https://www.mongodb.org/static/pgp/server-7.0.asc | gpg --dearmor -o /usr/share/keyrings/mongodb-server-7.0.gpg 2>/dev/null
if [ -f /usr/share/keyrings/mongodb-server-7.0.gpg ] && [ -s /usr/share/keyrings/mongodb-server-7.0.gpg ]; then
    apt-get update 2>/dev/null && apt-get install -y mongodb-mongosh 2>/dev/null || true
fi

retry() {
    local n=0
    local max=5
    local delay=10
    until [ $n -ge $max ]; do
        "$@" && return
        n=$((n+1))
        echo "Retrying ($n/$max)..."
        sleep $delay
    done
    return 1
}

# Docker Compose standalone
retry curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose 2>/dev/null || true

# kubectl
KUBE_LATEST=$(retry curl -L -s https://dl.k8s.io/release/stable.txt)
if [ -n "$KUBE_LATEST" ]; then
    retry curl -LO "https://dl.k8s.io/release/$KUBE_LATEST/bin/linux/amd64/kubectl"
    chmod +x kubectl && mv kubectl /usr/local/bin/
fi

# Helm
retry curl -fsSL https://get.helm.sh/helm-v3.17.2-linux-amd64.tar.gz -o /tmp/helm.tar.gz && \
    tar -xzf /tmp/helm.tar.gz -C /tmp && \
    mv /tmp/linux-amd64/helm /usr/local/bin/helm
rm -rf /tmp/helm.tar.gz /tmp/linux-amd64 2>/dev/null

# HashiCorp tools
retry curl -fsSL https://apt.releases.hashicorp.com/gpg | gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg 2>/dev/null
if [ -f /usr/share/keyrings/hashicorp-archive-keyring.gpg ]; then
    echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" > /etc/apt/sources.list.d/hashicorp.list
    apt-get update && apt-get install -y terraform packer vault consul
fi

# Jenkins
retry curl -fsSL -o /usr/share/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2023.key
if [ -f /usr/share/keyrings/jenkins-keyring.asc ] && [ -s /usr/share/keyrings/jenkins-keyring.asc ]; then
    echo "deb [signed-by=/usr/share/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" > /etc/apt/sources.list.d/jenkins.list
    apt-get update && apt-get install -y jenkins 2>/dev/null || true
fi

# AWS CLI
retry curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip"
if [ -f /tmp/awscliv2.zip ]; then
    unzip -q /tmp/awscliv2.zip -d /tmp && /tmp/aws/install
fi
rm -rf /tmp/aws /tmp/awscliv2.zip 2>/dev/null

# Azure CLI
retry curl -sL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor -o /usr/share/keyrings/microsoft-archive-keyring.gpg 2>/dev/null
if [ -f /usr/share/keyrings/microsoft-archive-keyring.gpg ]; then
    echo "deb [signed-by=/usr/share/keyrings/microsoft-archive-keyring.gpg] https://packages.microsoft.com/repos/azure-cli/ $(lsb_release -cs) main" > /etc/apt/sources.list.d/azure-cli.list
    apt-get update && apt-get install -y azure-cli 2>/dev/null || true
fi

# GCP SDK
retry curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg | gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg 2>/dev/null
if [ -f /usr/share/keyrings/cloud.google.gpg ]; then
    echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" > /etc/apt/sources.list.d/google-cloud-sdk.list
    apt-get update && apt-get install -y google-cloud-sdk google-cloud-sdk-gke-gcloud-auth-plugin 2>/dev/null || true
fi

# eksctl
retry wget -O /tmp/eksctl.tar.gz https://github.com/eksctl-io/eksctl/releases/latest/download/eksctl_Linux_amd64.tar.gz
if [ -f /tmp/eksctl.tar.gz ]; then
    tar -xzf /tmp/eksctl.tar.gz -C /usr/local/bin 2>/dev/null || true
fi
rm -f /tmp/eksctl.tar.gz

# Security tools
retry curl -sSfL https://raw.githubusercontent.com/anchore/grype/main/install.sh | sh -s -- -b /usr/local/bin 2>/dev/null || true
retry curl -sSfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin 2>/dev/null || true

# K9s
K9S_URL=$(retry curl -s https://api.github.com/repos/derailed/k9s/releases/latest | grep "browser_download_url.*Linux_amd64.tar.gz" | cut -d '"' -f 4)
if [ -n "$K9S_URL" ]; then
    retry curl -L "$K9S_URL" | tar -xzf - -C /usr/local/bin k9s 2>/dev/null || true
fi

# ArgoCD
retry curl -LO https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
if [ -f argocd-linux-amd64 ]; then
    chmod +x argocd-linux-amd64 && mv argocd-linux-amd64 /usr/local/bin/argocd
fi

# Kustomize
retry curl -sL https://github.com/kubernetes-sigs/kustomize/releases/latest/download/kustomize_latest_linux_amd64.tar.gz | tar -xzf - -C /usr/local/bin 2>/dev/null || true

# Kind
retry curl -Lo /usr/local/bin/kind https://github.com/kubernetes-sigs/kind/releases/latest/download/kind-linux-amd64
chmod +x /usr/local/bin/kind 2>/dev/null || true

# Istio
retry curl -L https://github.com/istio/istio/releases/latest/download/istioctl-linux-amd64.tar.gz -o /tmp/istioctl.tar.gz
if [ -f /tmp/istioctl.tar.gz ]; then
    tar -xzf /tmp/istioctl.tar.gz -C /usr/local/bin && mv /usr/local/bin/istioctl /usr/local/bin/istioctl 2>/dev/null || true
fi
rm -f /tmp/istioctl.tar.gz

# Atlantis
retry curl -fsSL https://github.com/runatlantis/atlantis/releases/latest/download/atlantis_linux_amd64.tar.gz -o /tmp/atlantis.tar.gz
if [ -f /tmp/atlantis.tar.gz ]; then
    tar -xzf /tmp/atlantis.tar.gz -C /usr/local/bin atlantis 2>/dev/null || true
fi
rm -f /tmp/atlantis.tar.gz

# etcd
retry curl -LO https://github.com/etcd-io/etcd/releases/latest/download/etcd-linux-amd64.tar.gz -o /tmp/etcd.tar.gz
if [ -f /tmp/etcd.tar.gz ]; then
    tar -xzf /tmp/etcd.tar.gz -C /tmp && mv /tmp/etcd-*-linux-amd64/etcd /tmp/etcd-*-linux-amd64/etcdctl /usr/local/bin/ 2>/dev/null || true
fi
rm -rf /tmp/etcd.tar.gz /tmp/etcd-*-linux-amd64 2>/dev/null

# cfssl
retry curl -LO https://github.com/cloudflare/cfssl/releases/latest/download/cfssl_linux-amd64 -o /tmp/cfssl
retry curl -LO https://github.com/cloudflare/cfssl/releases/latest/download/cfssljson_linux-amd64 -o /tmp/cfssljson
chmod +x /tmp/cfssl /tmp/cfssljson 2>/dev/null
mv /tmp/cfssl /usr/local/bin/cfssl 2>/dev/null || true
mv /tmp/cfssljson /usr/local/bin/cfssljson 2>/dev/null || true

# Python packages
pip3 install --no-cache-dir \
    ansible-lint yamllint boto3 botocore \
    requests pyyaml jinja2 pytest pytest-cov \
    flake8 black mypy pre-commit \
    invoke 2>/dev/null || true

# Node.js global packages
npm install -g yarn typescript ts-node eslint prettier serverless 2>/dev/null || true

# Go language
retry curl -fsSL https://go.dev/dl/go1.22.12.linux-amd64.tar.gz -o /tmp/go.tar.gz
if [ -f /tmp/go.tar.gz ]; then
    tar -C /usr/local -xzf /tmp/go.tar.gz
    ln -sf /usr/local/go/bin/go /usr/local/bin/go
    ln -sf /usr/local/go/bin/gofmt /usr/local/bin/gofmt
fi
rm -f /tmp/go.tar.gz

# Cleanup
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/*.tar.gz /tmp/aws /tmp/eksctl.tar.gz /tmp/etcd* 2>/dev/null || true
