# Exercise 4: Directory Services and LDAP Identity

## Goal
Understand how LDAP stores identity, how applications authenticate against a directory, and what information is exposed in a directory query.

## Setup: Populate the LDAP directory
```bash
# Write a basic LDIF to create OUs and users
cat > /tmp/lab-users.ldif << 'EOF'
# Organizational units
dn: ou=users,dc=lab,dc=internal
objectClass: organizationalUnit
ou: users

dn: ou=groups,dc=lab,dc=internal
objectClass: organizationalUnit
ou: groups

# Users
dn: uid=alice,ou=users,dc=lab,dc=internal
objectClass: inetOrgPerson
objectClass: posixAccount
uid: alice
cn: Alice Smith
sn: Smith
mail: alice@lab.internal
userPassword: {SSHA}alice-hashed-pw
uidNumber: 1001
gidNumber: 1001
homeDirectory: /home/alice

dn: uid=bob,ou=users,dc=lab,dc=internal
objectClass: inetOrgPerson
objectClass: posixAccount
uid: bob
cn: Bob Jones
sn: Jones
mail: bob@lab.internal
userPassword: {SSHA}bob-hashed-pw
uidNumber: 1002
gidNumber: 1001
homeDirectory: /home/bob

# Groups
dn: cn=engineering,ou=groups,dc=lab,dc=internal
objectClass: groupOfNames
cn: engineering
member: uid=alice,ou=users,dc=lab,dc=internal
member: uid=bob,ou=users,dc=lab,dc=internal

dn: cn=admins,ou=groups,dc=lab,dc=internal
objectClass: groupOfNames
cn: admins
member: uid=alice,ou=users,dc=lab,dc=internal
EOF

docker exec clab-identity-lab-ldap ldapadd \
  -x -H ldap://localhost \
  -D "cn=admin,dc=lab,dc=internal" \
  -w adminpass \
  -f /tmp/lab-users.ldif
```

## Tasks

### 4a. Query the directory as an anonymous user
```bash
docker exec clab-identity-lab-client-a ldapsearch \
  -H ldap://10.30.0.11 \
  -x -b "dc=lab,dc=internal" \
  "(objectClass=person)"
```
- What attributes are returned without authentication?
- What is the security implication of anonymous LDAP reads?

### 4b. Authenticated bind
```bash
docker exec clab-identity-lab-client-a ldapsearch \
  -H ldap://10.30.0.11 \
  -D "uid=alice,ou=users,dc=lab,dc=internal" \
  -w alice-hashed-pw \
  -b "ou=users,dc=lab,dc=internal" \
  "(uid=alice)"
```
This is how most applications verify credentials: **bind as the user** and see if it succeeds.

### 4c. Group-based access control
Find all members of the admins group:
```bash
ldapsearch -H ldap://10.30.0.11 -x \
  -D "cn=admin,dc=lab,dc=internal" -w adminpass \
  -b "ou=groups,dc=lab,dc=internal" \
  "(cn=admins)" member
```
**Question**: An application checks `cn=admins` membership before granting access. What attack is possible if LDAP is unauthenticated/cleartext on the network?

### 4d. LDAP injection
Try this search filter from an application that builds queries naively:
```
Filter: (uid=alice)(objectClass=*)
```
What does `*)(uid=*))(|(uid=*` do as input to `(uid=INPUT)`?
This is the LDAP equivalent of SQL injection. How would you prevent it?

### 4e. Packet capture (plaintext LDAP)
From client-a, capture LDAP traffic while doing a bind:
```bash
docker exec clab-identity-lab-client-a tcpdump -i eth1 -A -nn port 389 &
# Then perform a bind with a password
ldapsearch -H ldap://10.30.0.11 -x -D "uid=alice,..." -w mypassword ...
```
Can you see the password in cleartext? Now understand why LDAPS (636) or STARTTLS matters.

## Key concepts
- **DN (Distinguished Name)**: hierarchical path to an entry — uniquely identifies it
- **Bind operation**: how LDAP authenticates — send DN + credential, server verifies
- **LDAP as identity store vs authentication provider**: directory holds attributes; your app does the bind
- **Anonymous reads**: default in many OpenLDAP configs; leaks org structure and email addresses
- **LDAP injection**: unsanitized filter strings allow filter escaping — always use parameterized filters
