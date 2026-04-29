# Exercise 2: Firewall Zone Policy

## Goal
Understand how nftables enforces the trust model at the edge. Test which flows are permitted vs denied and understand why.

## The trust model (from edge.nft)
| Source | Destination | Allowed |
|--------|-------------|---------|
| WAN    | DMZ         | TCP 80, 443 only |
| WAN    | INT         | Never (new flows) |
| DMZ    | INT         | TCP 389, 636 (LDAP) + TCP 8080 (Keycloak) only |
| INT    | DMZ         | All |
| INT    | WAN         | All (masquerade SNAT) |

## Tasks

### 2a. Load the nftables ruleset on edge
```bash
docker exec clab-identity-lab-edge nft -f /etc/nftables.conf
docker exec clab-identity-lab-edge nft list ruleset
```

### 2b. Verify WAN → DMZ (should work on port 80)
```bash
docker exec clab-identity-lab-attacker curl -v http://10.10.0.10/health
docker exec clab-identity-lab-attacker curl -v http://10.10.0.10:8080/    # should fail
```

### 2c. Verify WAN → INT is blocked
```bash
docker exec clab-identity-lab-attacker curl --connect-timeout 3 http://10.20.0.100/
# Expected: timeout (DROP, not REJECT — why does that matter?)
```
**Question**: Why does the firewall DROP rather than REJECT? What does this reveal to an attacker?

### 2d. Verify DMZ → INT restrictions
Exec into dmz-web and try to reach internal hosts:
```bash
docker exec clab-identity-lab-dmz-web wget -qO- --timeout=3 http://10.30.0.12:8080/   # keycloak — allowed
docker exec clab-identity-lab-dmz-web wget -qO- --timeout=3 http://10.20.0.100/       # workstation — blocked
```

### 2e. Packet tracing (advanced)
Use nftrace to see rule decisions in real time:
```bash
# Terminal 1: watch trace
docker exec clab-identity-lab-edge nft monitor trace

# Terminal 2: generate traffic
docker exec clab-identity-lab-attacker curl --connect-timeout 2 http://10.10.0.10/
```
You'll see each rule evaluated. Find the chain/rule that makes the accept decision.

### 2f. Modify the policy (break then fix)
Add a rule that temporarily allows attacker → INT on port 22:
```bash
docker exec clab-identity-lab-edge nft add rule inet filter forward \
  iif eth1 oif eth3 tcp dport 22 ct state new accept
```
Verify it works, then remove it:
```bash
# List rules with handles
docker exec clab-identity-lab-edge nft -a list chain inet filter forward
# Delete by handle number
docker exec clab-identity-lab-edge nft delete rule inet filter forward handle <N>
```

## Key concepts
- **Defense in depth**: routing limits reachability; firewall enforces policy on what routing permits
- **Least privilege**: DMZ gets only the access it operationally needs (LDAP + token endpoint)
- **Stateful inspection**: why `ct state established,related` must come before the drop rule
- **DROP vs REJECT**: information leakage trade-offs
