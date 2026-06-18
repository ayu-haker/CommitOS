#!/bin/bash
set -e

NAME="commitos"
VERSION="1.0.0"
DOCKER_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(dirname "$DOCKER_DIR")"

echo "  Building CommitOS Docker Image..."
echo "  =========================================="
echo "  Image: $NAME:$VERSION"
echo "  Tag:   $NAME:latest"
echo ""

docker build \
  --build-arg BUILD_DATE=$(date -u +'%Y-%m-%dT%H:%M:%SZ') \
  --build-arg VERSION=$VERSION \
  -t "$NAME:$VERSION" \
  -t "$NAME:latest" \
  "$DOCKER_DIR"

echo ""
echo "  Build complete!"
echo "  =========================================="
echo "  Run: docker run --rm -it $NAME:latest"
echo "  Run with Docker socket: docker run --rm -it -v /var/run/docker.sock:/var/run/docker.sock commitos:latest"
echo ""
