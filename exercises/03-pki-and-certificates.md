# Exercise 3: PKI and Certificate-Based Identity

## Goal
Understand how a private CA establishes identity through certificate chains, how trust is rooted, and how mTLS uses certificates for mutual authentication.

## Setup: Initialize Step-CA
```bash
# Exec into CA node
docker exec -it clab-identity-lab-ca sh

# Initialize the CA (run once)
step ca init \
  --name "Lab Internal CA" \
  --dns "ca.lab.internal,10.30.0.10" \
  --address ":9000" \
  --provisioner "admin@lab.internal" \
  --password-file /dev/stdin <<< "labpassword"

# Start the CA
step-ca /home/step/.step/config/ca.json --password-file /dev/stdin <<< "labpassword" &
```

## Tasks

### 3a. Examine the CA certificate
```bash
docker exec clab-identity-lab-ca step certificate inspect /home/step/.step/certs/root_ca.crt
```
- What is the Subject? Is it self-signed (Issuer == Subject)?
- What key usages does it have? Why does `keyCertSign` matter?
- What's the validity period? Why do root CAs often have long validity?

### 3b. Issue a certificate for the DMZ web server
```bash
# From client-a, request a cert for dmz-web
docker exec clab-identity-lab-client-a \
  step ca certificate dmz-web.lab.internal dmz-web.crt dmz-web.key \
  --ca-url https://10.30.0.10:9000 \
  --root <(docker exec clab-identity-lab-ca cat /home/step/.step/certs/root_ca.crt) \
  --not-after 24h
```

### 3c. Inspect the issued cert and verify the chain
```bash
docker exec clab-identity-lab-client-a step certificate inspect dmz-web.crt
```
- What is the issuer? How does it chain back to the root CA?
- What SANs (Subject Alternative Names) are present? Why does the hostname need to be in the SAN, not just the CN?

### 3d. Configure nginx to use TLS
Copy the cert into dmz-web and update nginx to serve HTTPS:
```bash
docker cp dmz-web.crt clab-identity-lab-dmz-web:/etc/nginx/ssl/
docker cp dmz-web.key clab-identity-lab-dmz-web:/etc/nginx/ssl/
```
Then from client-a, test with and without the CA:
```bash
# Fails (unknown CA)
docker exec clab-identity-lab-client-a curl https://10.10.0.10/
# Works (CA trusted)
docker exec clab-identity-lab-client-a curl \
  --cacert root_ca.crt https://dmz-web.lab.internal/
```
**Question**: What is the attacker doing when they MITM TLS without your CA's root cert loaded?

### 3e. mTLS — mutual authentication
Issue a client certificate and configure nginx to require it:
```bash
# Issue cert for client-a
step ca certificate "client-a@lab.internal" client-a.crt client-a.key \
  --ca-url https://10.30.0.10:9000 --root root_ca.crt

# curl with client cert
curl --cacert root_ca.crt \
     --cert client-a.crt --key client-a.key \
     https://dmz-web.lab.internal/protected
```
**Question**: What does mTLS prove that a username/password cannot? What does it NOT prove?

### 3f. Certificate revocation
Revoke the client-a cert and observe the effect:
```bash
docker exec clab-identity-lab-ca \
  step ca revoke --ca-url https://localhost:9000 \
  --cert /path/to/client-a.crt --key /path/to/client-a.key
```
Check the CRL or OCSP response. Why is revocation hard in practice?

## Key concepts
- **Chain of trust**: root CA → intermediate CA → leaf cert — you only need to trust the root
- **SAN vs CN**: browsers/clients now require hostname in SAN; CN is legacy
- **mTLS**: both sides prove identity via cert; stronger than passwords (can't be phished, not replayable)
- **Revocation gap**: CRLs and OCSP stapling exist because TLS alone has no built-in revocation check
