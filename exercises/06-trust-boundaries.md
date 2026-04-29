# Exercise 6: Trust Boundaries — End-to-End Scenarios

## Goal
Synthesize everything: trace real attack paths, understand where the trust model holds, and where it breaks.

## Scenario A: Attacker scans for open ports from the internet

```bash
# From attacker node — what's reachable?
docker exec clab-identity-lab-attacker nmap -p 80,443,389,8080,9000,22 10.10.0.10
docker exec clab-identity-lab-attacker nmap -p 80,443,389,8080,9000,22 10.20.0.100  # can't reach
```
- Port 80 on DMZ: open (intended)
- Internal IPs: unreachable (routing + firewall)

**Question**: What if the edge firewall were misconfigured to ACCEPT all forward traffic? What's the minimum misconfiguration that leaks internal access?

---

## Scenario B: DMZ web server is compromised

The attacker now has a shell in `dmz-web`. What can they reach?
```bash
docker exec clab-identity-lab-dmz-web sh -c "
  echo '--- Probing internal network ---'
  for ip in 10.30.0.{10..14}; do
    nc -zv -w1 \$ip 389 2>&1 || true   # LDAP — blocked
    nc -zv -w1 \$ip 8080 2>&1 || true  # Keycloak — allowed
    nc -zv -w1 \$ip 9000 2>&1 || true  # Step-CA — blocked
  done
  echo '--- Probing corp workstations ---'
  nc -zv -w1 10.20.0.100 22 2>&1 || true  # blocked
"
```

**Defense**: The firewall (DMZ → INT policy) limits lateral movement to only what the app operationally needs.

**Question**: Even with only Keycloak access, what can a compromised DMZ server do? What would you add to limit it further? (Hint: client_secret rotation, client certificate auth for the service account.)

---

## Scenario C: Stolen JWT token

Alice's token is intercepted in transit (HTTP, not HTTPS).
```bash
# Attacker replays token to the protected endpoint
docker exec clab-identity-lab-attacker curl \
  -H "Authorization: Bearer <ALICE_TOKEN>" \
  http://10.10.0.10/protected
```
**Questions**:
1. Does this work? Why?
2. What is the maximum window of opportunity (look at `exp` in the token)?
3. How would mTLS or DPoP (Demonstrating Proof-of-Possession) prevent replay?

---

## Scenario D: Rogue CA / MITM

Suppose an attacker sets up their own CA and issues a cert for `dmz-web.lab.internal`.
```bash
# Generate a rogue cert
docker exec clab-identity-lab-attacker \
  openssl req -x509 -newkey rsa:2048 -keyout rogue.key -out rogue.crt -days 1 -nodes \
  -subj "/CN=dmz-web.lab.internal"
```
Can they use this cert to impersonate the DMZ web server?
```bash
docker exec clab-identity-lab-client-a curl \
  --cacert /path/to/root_ca.crt \
  https://dmz-web.lab.internal/   # served with rogue cert
# Expected: SSL handshake failure — cert not signed by trusted CA
```
**Key insight**: Clients that pin the internal CA root reject any cert not signed by it, even one with a valid hostname.

---

## Scenario E: Lateral movement via identity

Alice's credentials are leaked (plaintext LDAP sniff from Exercise 4). Attacker now has alice/password.
```bash
# Get a token as Alice
TOKEN=$(curl -s -d "grant_type=password&username=alice&password=alicepass&client_id=dmz-webapp&client_secret=X" \
  http://10.30.0.12:8080/realms/lab-internal/protocol/openid-connect/token | jq -r .access_token)

# Use token to reach protected resources
curl -H "Authorization: Bearer $TOKEN" http://10.10.0.10/protected
```
**Defense layers that help**:
- LDAPS prevents credential sniffing (Exercise 4e)
- MFA at Keycloak level (password alone isn't enough)
- Short-lived tokens limit the window
- Audit logs at Keycloak show anomalous login location/time

---

## Trust boundary summary table

| What was compromised | What the attacker gains | What stops further movement |
|---------------------|------------------------|----------------------------|
| Attacker on internet | Can reach port 80 on DMZ only | Firewall + routing |
| DMZ web server | Can call Keycloak API | Firewall (no LDAP, no corp LAN) |
| Valid JWT token | Can call authenticated API endpoints | Token expiry, audience binding |
| LDAP cleartext creds | Can authenticate as user | MFA, short token lifetime |
| Root CA private key | Can issue trusted certs | Certificate pinning, monitoring |

## Final questions
1. What is the weakest link in this architecture?
2. What would you add to achieve "zero trust" (verify every request regardless of network location)?
3. Where does implicit trust still exist (e.g., inside the identity segment — can `ldap` talk to `ca`)?
