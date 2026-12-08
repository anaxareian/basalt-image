#!/usr/bin/env bash
# Build (and optionally push) this app's Basalt image for the Olares node.
# GHCR is the default registry; Docker Hub works by setting REG.
#
# GitHub Container Registry (recommended):
#   GHCR_USER=<github-username> ./build.sh                       # build only
#   GHCR_USER=<github-username> PUSH=1 GHCR_TOKEN=<classic PAT with write:packages> ./build.sh
#
# Docker Hub:
#   REG=<dockerhub-user> PUSH=1 DOCKER_USER=<user> DOCKER_TOKEN=<token> ./build.sh
#
# Olares only pulls images, so a build is not enough: the image has to land in a
# registry the node can reach. On GHCR, make the package PUBLIC — public packages
# are free, private packages draw on the plan's storage quota (Free: 500 MB, and
# this image is gigabytes), and olares-cli cannot store a private-registry
# credential (`settings advanced registries` is read-only).
# GHCR publishing requires a CLASSIC personal access token with write:packages;
# fine-grained tokens are not accepted. The token is read from stdin: never a
# password in a command argument.
#
# The node is amd64, so the build is pinned to linux/amd64.
set -euo pipefail
cd "$(dirname "$0")"

VER=${VER:-0.7.1}

if [ -n "${GHCR_USER:-}" ]; then
  REGISTRY=ghcr.io
  NS=$(printf '%s' "$GHCR_USER" | tr '[:upper:]' '[:lower:]')
  USER_LOGIN=$GHCR_USER
  TOKEN=${GHCR_TOKEN:-}
elif [ -n "${REG:-}" ]; then
  REGISTRY=docker.io
  NS=$REG
  USER_LOGIN=${DOCKER_USER:-$REG}
  TOKEN=${DOCKER_TOKEN:-}
else
  echo "set GHCR_USER=<github-username> (or REG=<dockerhub-user>)" >&2
  exit 1
fi

IMAGE="${REGISTRY}/${NS}/basalt:${VER}-cuda13"

docker build --platform linux/amd64 -f Dockerfile \
  --build-arg BASALT_VERSION="v${VER}" \
  -t "$IMAGE" .

echo
echo "built $IMAGE"
echo "put this in basaltswiftiq3s/values.yaml:"
echo "  images:"
echo "    basalt: ${IMAGE}"

if [ "${PUSH:-0}" = "1" ]; then
  [ -n "$TOKEN" ] || { echo "set GHCR_TOKEN (or DOCKER_TOKEN) to a registry access token" >&2; exit 1; }
  printf '%s' "$TOKEN" | docker login "$REGISTRY" --username "$USER_LOGIN" --password-stdin
  docker push "$IMAGE"
  echo "pushed $IMAGE"
  if [ "$REGISTRY" = ghcr.io ]; then
    echo
    echo "A first push creates the package as PRIVATE. Make it public before installing:"
    echo "  https://github.com/settings/packages  ->  basalt  ->  Package settings  ->  Change visibility  ->  Public"
  fi
fi
