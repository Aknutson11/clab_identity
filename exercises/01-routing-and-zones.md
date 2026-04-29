# Exercise 1: Routing and Trust Zones

## Goal
Understand how traffic flows through zones and why routing topology enforces trust boundaries even before any firewall rules.

## Topology recap
```
[attacker] ─── [internet] ─── [edge] ─── [core] ─── [client-a]
                                 │                └── [client-b]
                               [dmz-web]          └── [ca/ldap/keycloak]
```

## Tasks

### 1a. Trace the path from client-a to the internet
```bash
docker exec clab-identity-lab-client-a traceroute 203.0.113.1
```
- How many hops? Which node is the default gateway?
- Can you identify the zone boundary crossing (10.20 → 10.99 → 10.0)?

### 1b. Can the attacker reach internal hosts directly?
```bash
docker exec clab-identity-lab-attacker ping -c3 10.20.0.100   # client-a
docker exec clab-identity-lab-attacker ping -c3 10.30.0.10    # ca
```
- Why does this fail even without explicit firewall rules? (Hint: routing.)
- What would an attacker need to do to reach internal hosts? (Hint: the edge is the only path.)

### 1c. Inspect the edge's routing table
```bash
docker exec clab-identity-lab-edge vtysh -c "show ip route"
```
- Find the BGP route to the internet.
- Find the static routes for DMZ and internal.

### 1d. BGP session inspection
```bash
docker exec clab-identity-lab-edge vtysh -c "show bgp summary"
docker exec clab-identity-lab-internet vtysh -c "show bgp neighbors 10.0.0.2 advertised-routes"
```
- What prefixes does the internet advertise to edge? (Should only be default: 0.0.0.0/0)
- Why does the FILTER-INBOUND route-map matter here? What happens if you remove it?

### 1e. Asymmetric routing experiment
From client-a, reach dmz-web:
```bash
docker exec clab-identity-lab-client-a curl http://10.10.0.10/health
```
Trace the return path. Does it go back through core → edge? Why does the firewall need to see both directions of a flow (stateful inspection)?

## Key concepts
- **Routing as a trust boundary**: unreachable ≠ firewalled, but routing controls reachability before firewall runs
- **BGP route filtering**: controlling what prefixes you accept from untrusted peers
- **Stateful vs stateless firewalling**: why `ct state established,related accept` is needed
