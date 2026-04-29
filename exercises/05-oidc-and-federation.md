# Exercise 5: OIDC, OAuth2 and Identity Federation

## Goal
Understand how Keycloak federates identity from LDAP, issues JWT access tokens, and how an application in the DMZ can validate those tokens without touching the internal identity store.

## Setup: Configure Keycloak
Access Keycloak admin UI via the management network (or port-forward):
```bash
# Port-forward Keycloak to your laptop for browser access
ssh -L 8080:172.20.0.32:8080 user@<orbstack-vm-ip>
# Then open: http://localhost:8080
```

1. Log in: admin / adminpass
2. Create realm: `lab-internal`
3. Add LDAP user federation:
   - Vendor: Other
   - Connection URL: `ldap://10.30.0.11`
   - Bind DN: `cn=admin,dc=lab,dc=internal`
   - Bind credential: `adminpass`
   - User DN: `ou=users,dc=lab,dc=internal`
   - Username LDAP attribute: `uid`
   - Sync and test connection
4. Create a client: `dmz-webapp` (type: confidential, standard flow + direct access grants)

## Tasks

### 5a. Get an access token via Resource Owner Password Credentials (ROPC)
```bash
TOKEN=$(docker exec clab-identity-lab-client-a curl -s \
  -d "client_id=dmz-webapp" \
  -d "client_secret=<your-secret>" \
  -d "grant_type=password" \
  -d "username=alice" \
  -d "password=alice-hashed-pw" \
  http://10.30.0.12:8080/realms/lab-internal/protocol/openid-connect/token \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")

echo $TOKEN
```

### 5b. Inspect the JWT
```bash
echo $TOKEN | cut -d. -f2 | base64 -d 2>/dev/null | python3 -m json.tool
```
Identify:
- `sub` — who the token is about
- `iss` — who issued it (which IdP)
- `aud` — which audience/application it's for
- `exp` — when it expires
- `realm_access.roles` — what roles are included

**Question**: JWT claims are just base64-encoded JSON. What stops you from editing them?

### 5c. Token validation without calling Keycloak (offline validation)
Download Keycloak's public key and verify the signature locally:
```bash
# Get the JWKS (public keys)
curl http://10.30.0.12:8080/realms/lab-internal/protocol/openid-connect/certs

# Use step to verify
echo $TOKEN | step crypto jwt verify \
  --jwks <(curl -s http://10.30.0.12:8080/realms/lab-internal/protocol/openid-connect/certs) \
  --iss http://10.30.0.12:8080/realms/lab-internal \
  --aud dmz-webapp
```
**Key insight**: The DMZ application can verify tokens using only the public key. It never needs to contact LDAP or pass credentials internally. This is the federation value.

### 5d. Token introspection (online validation)
```bash
curl -s \
  -d "client_id=dmz-webapp&client_secret=<secret>&token=$TOKEN" \
  http://10.30.0.12:8080/realms/lab-internal/protocol/openid-connect/token/introspect \
  | python3 -m json.tool
```
- Compare to offline validation: when would you use each?
- What's the latency cost of introspection? The security benefit?

### 5e. Trust boundary: DMZ app talks to Keycloak but not LDAP
The firewall rule allows DMZ → INT on port 8080 (Keycloak) but blocks DMZ → INT on port 389 (LDAP).
Verify:
```bash
docker exec clab-identity-lab-dmz-web wget --timeout=3 -qO- http://10.30.0.12:8080/health  # allowed
docker exec clab-identity-lab-dmz-web wget --timeout=3 -qO- ldap://10.30.0.11/             # blocked
```
**Why does this matter?** If the DMZ server is compromised, the attacker can get tokens but cannot directly query all user accounts from LDAP. The blast radius is reduced.

### 5f. Token replay attack
Copy Alice's token and use it as Bob from another client:
```bash
docker exec clab-identity-lab-client-b curl \
  -H "Authorization: Bearer $TOKEN" \
  http://10.10.0.10/protected
```
**Question**: The token works from any client. What mechanism(s) limit the damage from a stolen token? (Hint: `exp`, audience binding, token binding, DPoP.)

## Key concepts
- **Identity federation**: Keycloak bridges LDAP identity → OIDC tokens; apps never touch LDAP
- **JWT structure**: header.payload.signature — signature is what makes it tamper-proof
- **Offline vs online validation**: trade-off between latency (introspection) and revocation lag (JWKS)
- **Blast radius reduction**: zone policy limits what a compromised DMZ host can reach
- **Bearer tokens**: possession = authorization; protect with short expiry + refresh tokens
