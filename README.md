# Identity Lab — ContainerLab Environment

A multi-zone network lab for learning routing, PKI, identity federation, and trust boundary enforcement.

## Architecture

```
                   ┌─────────────┐
                   │  internet   │  AS 65000  203.0.113.0/24
                   └──┬──────┬───┘
                      │      │
              10.0.0.0/30  10.0.1.0/30
                      │      │
                   ┌──┴──┐  ┌┴──────────┐
                   │ edge │  │ attacker  │
                   │ FW   │  │ (netshoot)│
                   └┬─┬─┬─┘  └───────────┘
          ┌─────────┘ │ └─────────────┐
   10.10.0.0/24       │        10.99.0.0/30
          │     10.99.0.0/30          │
   ┌──────┴───┐        │       ┌──────┴────┐
   │ dmz-web  │        │       │   core    │
   │ (nginx)  │        │       │  (router) │
   └──────────┘        │       └──┬─────┬──┘
                                  │     │
                      10.30.0.0/24│     │10.20.0.0/24
                                  │     │
               ┌──────────────────┘     └────────────────┐
               │                                         │
    ┌──────────┴───────────────────┐      ┌──────────────┴──────────┐
    │    Identity Segment          │      │    Corp Workstations     │
    │  ca         10.30.0.10       │      │  client-a  10.20.0.100  │
    │  ldap       10.30.0.11       │      │  client-b  10.20.0.101  │
    │  keycloak   10.30.0.12       │      └─────────────────────────┘
    │  radius     10.30.0.13       │
    └──────────────────────────────┘
```

### Zone trust model
| Zone | Trust level | Network |
|------|-------------|---------|
| Internet / WAN | Untrusted | 10.0.0.0/30 |
| DMZ | Semi-trusted (reachable from WAN on 80/443) | 10.10.0.0/24 |
| Corp LAN | Trusted internal | 10.20.0.0/24 |
| Identity | Trusted, restricted | 10.30.0.0/24 |
| Attacker | Simulated external threat | 10.0.1.0/30 |

## Quick start

### 1. Install dependencies (run on OrbStack Ubuntu VM)
```bash
chmod +x scripts/install-deps.sh
./scripts/install-deps.sh
```

### 2. Deploy the topology
```bash
sudo clab deploy -t topology.yml
```

### 3. Bootstrap IP addressing
```bash
chmod +x scripts/bootstrap.sh
./scripts/bootstrap.sh
```

### 4. Verify connectivity
```bash
# Client can reach DMZ
docker exec clab-identity-lab-client-a curl http://10.10.0.10/health

# Attacker cannot reach internal hosts
docker exec clab-identity-lab-attacker curl --connect-timeout 3 http://10.20.0.100/ || echo "blocked (expected)"
```

### 5. Tear down
```bash
sudo clab destroy -t topology.yml
```

## Exercises (do in order)

| # | Topic | File |
|---|-------|------|
| 1 | Routing and zone topology | [exercises/01-routing-and-zones.md](exercises/01-routing-and-zones.md) |
| 2 | Firewall zone policy (nftables) | [exercises/02-firewall-zones.md](exercises/02-firewall-zones.md) |
| 3 | PKI and certificate-based identity | [exercises/03-pki-and-certificates.md](exercises/03-pki-and-certificates.md) |
| 4 | LDAP directory services | [exercises/04-ldap-identity.md](exercises/04-ldap-identity.md) |
| 5 | OIDC / OAuth2 and identity federation | [exercises/05-oidc-and-federation.md](exercises/05-oidc-and-federation.md) |
| 6 | Trust boundary scenarios (end-to-end) | [exercises/06-trust-boundaries.md](exercises/06-trust-boundaries.md) |

## Node cheat sheet

| Node | How to access | Purpose |
|------|--------------|---------|
| edge | `docker exec -it clab-identity-lab-edge bash` | FRR + nftables firewall |
| core | `docker exec -it clab-identity-lab-core vtysh` | Internal router (OSPF) |
| dmz-web | `docker exec -it clab-identity-lab-dmz-web sh` | nginx in DMZ |
| ca | `docker exec -it clab-identity-lab-ca sh` | Step-CA (PKI) |
| ldap | `docker exec -it clab-identity-lab-ldap bash` | OpenLDAP |
| keycloak | `http://172.20.0.32:8080` (mgmt network) | OIDC / identity federation |
| client-a/b | `docker exec -it clab-identity-lab-client-a bash` | netshoot — has curl, nmap, tcpdump, ldapsearch, step |
| attacker | `docker exec -it clab-identity-lab-attacker bash` | netshoot — simulates external attacker |

## Key tools in netshoot
`curl`, `nmap`, `tcpdump`, `tshark`, `mtr`, `traceroute`, `ldapsearch`, `openssl s_client`, `step`
