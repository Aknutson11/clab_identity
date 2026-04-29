#!/usr/bin/env bash
# Run this inside the Ubuntu VM after clab deploy
# Configures IP addresses and routing for linux-kind nodes

set -euo pipefail

log() { echo "[bootstrap] $*"; }

# ── Helper ──────────────────────────────────────────────────────────────────
assign_ip() {
  local node=$1 iface=$2 ip=$3
  docker exec "$node" ip addr add "$ip" dev "$iface" 2>/dev/null || true
  docker exec "$node" ip link set "$iface" up
}

add_route() {
  local node=$1 dest=$2 via=$3
  docker exec "$node" ip route add "$dest" via "$via" 2>/dev/null || true
}

# ── Prefix: clab node names follow pattern clab-<lab-name>-<node> ──────────
LAB="identity-lab"
pfx="clab-${LAB}"

log "Configuring internet node..."
assign_ip "${pfx}-internet" eth1 10.0.0.1/30
assign_ip "${pfx}-internet" eth2 10.0.1.1/30

log "Configuring edge node..."
assign_ip "${pfx}-edge" eth1 10.0.0.2/30
assign_ip "${pfx}-edge" eth2 10.10.0.1/24
assign_ip "${pfx}-edge" eth3 10.99.0.1/30
docker exec "${pfx}-edge" sysctl -w net.ipv4.ip_forward=1
docker exec "${pfx}-edge" nft -f /etc/nftables.conf || log "nftables load failed — install nftables in the edge container"

log "Configuring core router..."
assign_ip "${pfx}-core" eth1 10.99.0.2/30
assign_ip "${pfx}-core" eth2 10.30.0.1/30   # ca
assign_ip "${pfx}-core" eth3 10.30.0.5/30   # ldap
assign_ip "${pfx}-core" eth4 10.30.0.9/30   # keycloak
assign_ip "${pfx}-core" eth5 10.30.0.13/30  # radius
assign_ip "${pfx}-core" eth6 10.20.0.1/30   # client-a
assign_ip "${pfx}-core" eth7 10.20.0.5/30   # client-b
docker exec "${pfx}-core" sysctl -w net.ipv4.ip_forward=1
add_route "${pfx}-core" 0.0.0.0/0 10.99.0.1

log "Configuring identity nodes..."
assign_ip "${pfx}-ca"       eth1 10.30.0.2/30
assign_ip "${pfx}-ldap"     eth1 10.30.0.6/30
assign_ip "${pfx}-keycloak" eth1 10.30.0.10/30
assign_ip "${pfx}-radius"   eth1 10.30.0.14/30
add_route "${pfx}-ca"       0.0.0.0/0 10.30.0.1
add_route "${pfx}-ldap"     0.0.0.0/0 10.30.0.5
add_route "${pfx}-keycloak" 0.0.0.0/0 10.30.0.9
add_route "${pfx}-radius"   0.0.0.0/0 10.30.0.13

log "Configuring DMZ..."
assign_ip "${pfx}-dmz-web" eth1 10.10.0.10/24
add_route "${pfx}-dmz-web" 0.0.0.0/0 10.10.0.1

log "Configuring workstations..."
assign_ip "${pfx}-client-a" eth1 10.20.0.2/30
assign_ip "${pfx}-client-b" eth1 10.20.0.6/30
add_route "${pfx}-client-a" 0.0.0.0/0 10.20.0.1
add_route "${pfx}-client-b" 0.0.0.0/0 10.20.0.5

log "Configuring attacker..."
assign_ip "${pfx}-attacker" eth1 10.0.1.2/30
add_route "${pfx}-attacker" 0.0.0.0/0 10.0.1.1

log "Bootstrap complete."
echo ""
echo "Zone summary:"
echo "  Internet  : 203.0.113.0/24 (simulated)"
echo "  WAN link  : 10.0.0.0/30"
echo "  DMZ       : 10.10.0.0/24"
echo "  Corp/LAN  : 10.20.0.0/24"
echo "  Identity  : 10.30.0.0/24"
echo "  Attacker  : 10.0.1.0/30"
