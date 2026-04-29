#!/usr/bin/env bash
# Run once on the OrbStack Ubuntu VM to install containerlab and dependencies
set -euo pipefail

echo "[deps] Installing containerlab (if not present)..."
if ! command -v clab &>/dev/null; then
  curl -sL https://containerlab.dev/setup | sudo bash -s "all"
else
  echo "[deps] containerlab is already installed"
fi

echo "[deps] Installing docker (if not present)..."
if ! command -v docker &>/dev/null; then
  curl -fsSL https://get.docker.com | sudo bash
  sudo usermod -aG docker "$USER"
  echo "[deps] Log out and back in for docker group to take effect"
fi

echo "[deps] Building custom edge image (frr + nftables)..."
docker build -t frr-edge:local "$(dirname "$0")/../images/frr-edge"

echo "[deps] Pulling container images (this takes a few minutes)..."
docker pull frrouting/frr:latest
docker pull nicolaka/netshoot:latest
docker pull nginx:alpine
docker pull osixia/openldap:1.5.0
docker pull smallstep/step-ca:latest
docker pull quay.io/keycloak/keycloak:24.0
docker pull freeradius/freeradius-server:latest

echo "[deps] Done. Run: cd ~/identity-lab && sudo clab deploy -t topology.yml"
