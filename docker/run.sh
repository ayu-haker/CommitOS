#!/bin/bash
set -e

NAME="commitos"
VERSION="1.0.0"

usage() {
    echo "Usage: $0 [options]"
    echo ""
    echo "Options:"
    echo "  -p, --privileged    Run with privileged mode (for Docker-in-Docker)"
    echo "  -d, --detach        Run in detached mode"
    echo "  -v, --volume DIR    Mount a volume (can be used multiple times)"
    echo "  --help              Show this help"
    exit 1
}

VOLUMES=""
DETACH=""
PRIVILEGED=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        -p|--privileged)
            PRIVILEGED="--privileged"
            shift
            ;;
        -d|--detach)
            DETACH="-d"
            shift
            ;;
        -v|--volume)
            VOLUMES="$VOLUMES -v $2"
            shift 2
            ;;
        --help)
            usage
            ;;
        *)
            usage
            ;;
    esac
done

echo "  Starting CommitOS Container..."
echo "  =========================================="

docker run --rm -it $DETACH $PRIVILEGED \
  --hostname commitos \
  -v /var/run/docker.sock:/var/run/docker.sock \
  $VOLUMES \
  "$NAME:$VERSION" \
  /bin/bash
