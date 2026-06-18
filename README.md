# CommitOS - DevOps Ready Operating System

A custom Linux-based OS (Docker image + Bootable ISO) pre-loaded with all essential DevOps tools.

## Quick Start (Docker)

```bash
cd docker
chmod +x build.sh run.sh

# Build
./build.sh

# Run interactively
./run.sh

# Run with Docker socket (to use Docker inside)
./run.sh --privileged
```

## Tools Included

| Category       | Tools |
|----------------|-------|
| Containers     | Docker, Docker-Compose, Kind |
| Orchestration  | kubectl, Helm, K9s, Istio, ArgoCD, Kustomize |
| IaC            | Terraform, Packer, Ansible |
| CI/CD          | Jenkins, Atlantis |
| Security       | Trivy, Grype, Vault, Consul |
| Cloud          | AWS CLI, Azure CLI, GCP SDK, eksctl |
| Languages      | Python3, Node.js, Java, Go, Rust |
| Monitoring     | Prometheus, Grafana |
| Databases      | PostgreSQL, MySQL, Redis, SQLite clients |

## Default Credentials

- User: `commitos` / Password: `commitos`
- Root: `root` / Password: `commitos`

## Building ISO

```bash
cd iso-build
sudo ./build-iso.sh
```

The ISO will be available in `releases/` directory.
