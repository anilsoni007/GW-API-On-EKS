# Module 07: TLS, SSL, and Certificate Management

## 🎯 Learning Objectives

Master TLS configuration and certificate management:
- Understand TLS/SSL fundamentals
- Configure HTTPS listeners on Gateway
- Install and configure cert-manager
- Automate Let's Encrypt certificate issuance
- Configure DNS-01 challenge with Route 53
- Manage multiple domain certificates
- Implement wildcard certificates
- Handle cross-namespace certificate references
- Configure TLS termination and passthrough
- Implement backend TLS (mTLS)

## 📚 Prerequisites

- Completed Modules 04-06
- Working Gateway
- Route 53 hosted zone
- Domain name you control
- cert-manager installed (Module 03)

## 📋 Table of Contents

1. [TLS/SSL Fundamentals](#1-tlsssl-fundamentals)
2. [Self-Signed Certificates (Testing)](#2-self-signed-certificates-testing)
3. [cert-manager Overview](#3-cert-manager-overview)
4. [Let's Encrypt HTTP-01 Challenge](#4-lets-encrypt-http-01-challenge)
5. [Let's Encrypt DNS-01 Challenge](#5-lets-encrypt-dns-01-challenge)
6. [Multiple Domain Certificates](#6-multiple-domain-certificates)
7. [Wildcard Certificates](#7-wildcard-certificates)
8. [Cross-Namespace Certificates](#8-cross-namespace-certificates)
9. [Certificate Rotation](#9-certificate-rotation)
10. [Production TLS Architecture](#10-production-tls-architecture)

---

## 1. TLS/SSL Fundamentals

### 1.1 What is TLS?

**TLS (Transport Layer Security)** encrypts traffic between client and server:

```
Without TLS (HTTP):
Client → "GET /api/users" → Server
         (visible to anyone)

With TLS (HTTPS):
Client → encrypted traffic → Server
         (not readable)
```

### 1.2 TLS Handshake Process

```
1. Client Hello
   └─> Client sends supported cipher suites

2. Server Hello
   └─> Server sends certificate + public key

3. Client Verifies Certificate
   ├─> Is it signed by trusted CA?
   ├─> Is domain name correct?
   └─> Is it not expired?

4. Key Exchange
   └─> Client and server agree on session key

5. Encrypted Communication
   └─> All traffic encrypted with session key
```

### 1.3 Certificate Components

**Certificate includes:**
- **Subject**: Domain name (CN=example.com)
- **Issuer**: Who signed it (Let's Encrypt, DigiCert, etc.)
- **Public Key**: For encryption
- **Validity Period**: Not before / Not after dates
- **Signature**: CA's signature proving authenticity

**Private Key:**
- Kept secret
- Used to decrypt traffic
- Never shared

### 1.4 Certificate Authorities (CA)

**Trusted CAs:**
- Let's Encrypt (free, automated)
- DigiCert
- GlobalSign
- AWS Certificate Manager (ACM)

**Certificate Chain:**

```
Root CA (in browser trust store)
  └─> Intermediate CA
      └─> Your Certificate (example.com)
```

### 1.5 TLS Termination vs Passthrough

**TLS Termination:**

```
Client → HTTPS → Gateway (decrypts) → HTTP → Backend Pod
                   │
                   └─ Certificate here
```

**Benefits:**
- Gateway can inspect traffic
- Gateway can route based on HTTP content
- Simpler backend configuration

**TLS Passthrough:**

```
Client → HTTPS → Gateway (forwards encrypted) → HTTPS → Backend Pod
                                                  │
                                                  └─ Certificate here
```

**Benefits:**
- End-to-end encryption
- Gateway can't see traffic (more secure)
- Required for some compliance

---

## 2. Self-Signed Certificates (Testing)

### 2.1 Generate Self-Signed Certificate

For testing without Let's Encrypt:

```bash
# Generate private key
openssl genrsa -out tls.key 2048

# Generate certificate (valid 365 days)
openssl req -new -x509 -key tls.key -out tls.crt -days 365 \
  -subj "/CN=demo.example.com"

# View certificate
openssl x509 -in tls.crt -text -noout
```

### 2.2 Create Kubernetes TLS Secret

```bash
kubectl create secret tls demo-tls-cert \
  --cert=tls.crt \
  --key=tls.key \
  -n demo

# Verify
kubectl get secret demo-tls-cert -n demo
kubectl describe secret demo-tls-cert -n demo
```

### 2.3 Configure Gateway with TLS

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: https-gateway
  namespace: demo
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: https
    protocol: HTTPS
    port: 443
    tls:
      mode: Terminate
      certificateRefs:
      - name: demo-tls-cert  # TLS Secret name
        namespace: demo
    allowedRoutes:
      namespaces:
        from: Same
```

**Apply:**

```bash
kubectl apply -f manifests/https-gateway.yaml

# Wait for Gateway to be Programmed
kubectl get gateway -n demo https-gateway -w
```

### 2.4 Test HTTPS

```bash
# Get ALB hostname
ALB_HOSTNAME=$(kubectl get gateway -n demo https-gateway -o jsonpath='{.status.addresses[0].value}')

# Test (will show certificate warning - expected for self-signed)
curl -k https://$ALB_HOSTNAME

# Or with specific host
curl -k -H "Host: demo.example.com" https://$ALB_HOSTNAME

# View certificate
openssl s_client -connect $ALB_HOSTNAME:443 -servername demo.example.com
```

**Note:** Self-signed certificates cause browser warnings. Use for testing only.

---

## 3. cert-manager Overview

### 3.1 What is cert-manager?

**cert-manager** automates certificate management in Kubernetes:
- Automatically requests certificates
- Handles renewals (before expiry)
- Integrates with Let's Encrypt, Vault, etc.
- Creates Kubernetes TLS Secrets

### 3.2 Core Resources

**Issuer / ClusterIssuer:**
- Defines how to issue certificates
- Issuer: namespace-scoped
- ClusterIssuer: cluster-wide

**Certificate:**
- Request for a certificate
- Specifies domains, issuer
- Creates TLS Secret automatically

**CertificateRequest:**
- Internal resource (created by Certificate)
- Tracks certificate issuance

**Challenge:**
- Internal resource for ACME validation
- HTTP-01 or DNS-01

### 3.3 Architecture

```
1. Create Certificate resource
   └─> spec:
       ├─ domains: ["example.com"]
       ├─ issuerRef: letsencrypt-prod
       └─ secretName: example-tls

2. cert-manager sees Certificate
   └─> Creates CertificateRequest

3. cert-manager contacts Let's Encrypt
   └─> Let's Encrypt responds with challenge

4. cert-manager creates Challenge resource
   └─> HTTP-01: Creates Ingress/HTTPRoute
   └─> DNS-01: Creates DNS record

5. Let's Encrypt validates challenge
   └─> Checks HTTP endpoint or DNS record

6. Certificate issued
   └─> cert-manager creates TLS Secret

7. Gateway uses TLS Secret
   └─> HTTPS works!
```

---

## 4. Let's Encrypt HTTP-01 Challenge

### 4.1 How HTTP-01 Works

Let's Encrypt validates domain ownership via HTTP:

```
1. You request certificate for example.com

2. Let's Encrypt says: "Prove you control example.com"
   └─> Place this token at http://example.com/.well-known/acme-challenge/TOKEN

3. cert-manager creates HTTPRoute for that path
   └─> Routes /.well-known/acme-challenge/* to cert-manager pod

4. Let's Encrypt fetches http://example.com/.well-known/acme-challenge/TOKEN
   └─> Validates token is correct

5. Certificate issued
```

**Requirements:**
- Domain must be publicly accessible via HTTP (port 80)
- DNS must point to your Gateway
- Cannot use for wildcard certificates

### 4.2 Create ClusterIssuer (HTTP-01)

```yaml
# manifests/letsencrypt-http01-issuer.yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    # Let's Encrypt production server
    server: https://acme-v02.api.letsencrypt.org/directory
    
    # Email for expiry notifications
    email: admin@example.com
    
    # Secret to store ACME account private key
    privateKeySecretRef:
      name: letsencrypt-prod
    
    # HTTP-01 solver configuration
    solvers:
    - http01:
        gatewayHTTPRoute:
          parentRefs:
          - name: https-gateway
            namespace: demo
            kind: Gateway
```

**Apply:**

```bash
kubectl apply -f manifests/letsencrypt-http01-issuer.yaml

# Verify
kubectl get clusterissuer letsencrypt-prod
kubectl describe clusterissuer letsencrypt-prod
```

### 4.3 Create Certificate

```yaml
# manifests/demo-certificate.yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: demo-example-com
  namespace: demo
spec:
  # Secret name to create
  secretName: demo-example-com-tls
  
  # Issuer to use
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  
  # Domain names
  dnsNames:
  - demo.example.com
  - www.demo.example.com
```

**Apply:**

```bash
kubectl apply -f manifests/demo-certificate.yaml

# Watch certificate status
kubectl get certificate -n demo demo-example-com -w

# Check detailed status
kubectl describe certificate -n demo demo-example-com

# Check CertificateRequest
kubectl get certificaterequest -n demo

# Check Challenge
kubectl get challenge -n demo
```

**Expected progression:**

```
1. Certificate created (Ready: False)
2. CertificateRequest created
3. Challenge created
4. HTTPRoute created for challenge
5. Let's Encrypt validates
6. Challenge completes
7. Certificate ready (Ready: True)
8. TLS Secret created
```

### 4.4 Verify Certificate

```bash
# Check TLS Secret was created
kubectl get secret -n demo demo-example-com-tls

# View certificate details
kubectl get secret -n demo demo-example-com-tls -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -text -noout

# Key information:
# - Issuer: Let's Encrypt
# - Valid dates
# - Subject: demo.example.com
```

### 4.5 Update Gateway to Use Certificate

```yaml
# manifests/gateway-with-letsencrypt.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: https-gateway
  namespace: demo
spec:
  gatewayClassName: aws-alb
  listeners:
  # HTTP listener (for ACME challenges and redirect)
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: Same
  
  # HTTPS listener
  - name: https
    protocol: HTTPS
    port: 443
    tls:
      mode: Terminate
      certificateRefs:
      - name: demo-example-com-tls  # Let's Encrypt certificate
        namespace: demo
    allowedRoutes:
      namespaces:
        from: Same
```

**Apply:**

```bash
kubectl apply -f manifests/gateway-with-letsencrypt.yaml

# Test HTTPS (no warning now!)
curl https://demo.example.com

# Verify certificate in browser
# Should show: Issued by Let's Encrypt
```

### 4.6 HTTP to HTTPS Redirect

```yaml
# manifests/http-redirect.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: http-to-https-redirect
  namespace: demo
spec:
  parentRefs:
  - name: https-gateway
    namespace: demo
    sectionName: http  # Attach to HTTP listener
  
  hostnames:
  - demo.example.com
  
  rules:
  - filters:
    - type: RequestRedirect
      requestRedirect:
        scheme: https
        statusCode: 301
```

**Apply:**

```bash
kubectl apply -f manifests/http-redirect.yaml

# Test
curl -I http://demo.example.com
# Should return: 301 Moved Permanently
# Location: https://demo.example.com
```

---

## 5. Let's Encrypt DNS-01 Challenge

### 5.1 Why DNS-01?

**Use DNS-01 when:**
- Need wildcard certificates (*.example.com)
- Gateway not publicly accessible
- Port 80 not available

**How it works:**

```
1. You request certificate for *.example.com

2. Let's Encrypt says: "Create DNS TXT record"
   └─> _acme-challenge.example.com TXT "token-value"

3. cert-manager creates DNS record via Route 53 API

4. Let's Encrypt queries DNS
   └─> Verifies TXT record exists

5. Certificate issued
```

### 5.2 Configure IAM for Route 53

**Already done in Module 03!** If not:

```bash
# Create IAM policy for Route 53 access
cat > route53-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "route53:GetChange",
      "Resource": "arn:aws:route53:::change/*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "route53:ChangeResourceRecordSets",
        "route53:ListResourceRecordSets"
      ],
      "Resource": "arn:aws:route53:::hostedzone/*"
    },
    {
      "Effect": "Allow",
      "Action": "route53:ListHostedZonesByName",
      "Resource": "*"
    }
  ]
}
EOF

aws iam create-policy \
    --policy-name CertManagerRoute53Policy \
    --policy-document file://route53-policy.json

# Create IAM role for cert-manager service account
eksctl create iamserviceaccount \
  --cluster=your-cluster \
  --namespace=cert-manager \
  --name=cert-manager \
  --attach-policy-arn=arn:aws:iam::$ACCOUNT_ID:policy/CertManagerRoute53Policy \
  --approve
```

### 5.3 Create ClusterIssuer (DNS-01)

```yaml
# manifests/letsencrypt-dns01-issuer.yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-dns
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: admin@example.com
    privateKeySecretRef:
      name: letsencrypt-dns
    
    solvers:
    - selector:
        dnsZones:
        - "example.com"
      dns01:
        route53:
          region: us-east-1
          hostedZoneID: Z1234567890ABC  # Your Route 53 zone ID
```

**Apply:**

```bash
kubectl apply -f manifests/letsencrypt-dns01-issuer.yaml

kubectl get clusterissuer letsencrypt-dns
kubectl describe clusterissuer letsencrypt-dns
```

### 5.4 Request Certificate with DNS-01

```yaml
# manifests/example-com-cert.yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: example-com
  namespace: gateway-system
spec:
  secretName: example-com-tls
  
  issuerRef:
    name: letsencrypt-dns
    kind: ClusterIssuer
  
  dnsNames:
  - example.com
  - "*.example.com"  # Wildcard!
```

**Apply:**

```bash
kubectl apply -f manifests/example-com-cert.yaml

# Watch progress
kubectl get certificate -n gateway-system example-com -w

# Check events
kubectl describe certificate -n gateway-system example-com

# Check Route 53 during challenge
aws route53 list-resource-record-sets --hosted-zone-id Z1234567890ABC | grep acme-challenge
```

**Timeline:**
- Challenge created: seconds
- DNS record created: 10-30 seconds
- DNS propagation: 1-2 minutes
- Let's Encrypt validation: 1-2 minutes
- **Total: 3-5 minutes**

---

## 6. Multiple Domain Certificates

### 6.1 Separate Certificates Per Domain

```yaml
# App1 certificate
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: app1-cert
  namespace: app1
spec:
  secretName: app1-tls
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  dnsNames:
  - app1.example.com
---
# App2 certificate
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: app2-cert
  namespace: app2
spec:
  secretName: app2-tls
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  dnsNames:
  - app2.example.com
```

**Gateway with multiple certificates:**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: multi-cert-gateway
  namespace: gateway-system
spec:
  gatewayClassName: aws-alb
  listeners:
  # Listener for app1.example.com
  - name: app1-https
    protocol: HTTPS
    port: 443
    hostname: app1.example.com
    tls:
      mode: Terminate
      certificateRefs:
      - name: app1-tls
        namespace: app1
  
  # Listener for app2.example.com
  - name: app2-https
    protocol: HTTPS
    port: 443
    hostname: app2.example.com
    tls:
      mode: Terminate
      certificateRefs:
      - name: app2-tls
        namespace: app2
```

### 6.2 Multi-Domain Certificate (SAN)

One certificate for multiple domains:

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: multi-domain-cert
  namespace: gateway-system
spec:
  secretName: multi-domain-tls
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  dnsNames:
  - example.com
  - www.example.com
  - app1.example.com
  - app2.example.com
  - api.example.com
```

**Limit:** Let's Encrypt allows up to 100 domains per certificate.

---

## 7. Wildcard Certificates

### 7.1 Request Wildcard Certificate

**Requires DNS-01 challenge:**

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: wildcard-example-com
  namespace: gateway-system
spec:
  secretName: wildcard-example-com-tls
  
  issuerRef:
    name: letsencrypt-dns  # Must use DNS-01
    kind: ClusterIssuer
  
  dnsNames:
  - "*.example.com"  # Wildcard
  - example.com      # Often include apex too
```

### 7.2 Use Wildcard Certificate

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: wildcard-gateway
  namespace: gateway-system
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: https
    protocol: HTTPS
    port: 443
    hostname: "*.example.com"  # Matches any subdomain
    tls:
      mode: Terminate
      certificateRefs:
      - name: wildcard-example-com-tls
        namespace: gateway-system
```

**Covers:**
- app1.example.com ✅
- app2.example.com ✅
- api.example.com ✅
- admin.example.com ✅
- anything.example.com ✅

**Does NOT cover:**
- example.com ❌ (apex domain - add separately)
- sub.app1.example.com ❌ (nested subdomain)

---

## 8. Cross-Namespace Certificates

### 8.1 Scenario

Gateway in `gateway-system` wants to use certificate from `certs` namespace:

```yaml
# Certificate in certs namespace
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: shared-cert
  namespace: certs
spec:
  secretName: shared-tls
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  dnsNames:
  - "*.example.com"
```

### 8.2 Create ReferenceGrant

```yaml
# manifests/referencegrant-cert.yaml
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: allow-gateway-to-certs
  namespace: certs  # Where Secret lives
spec:
  from:
  - group: gateway.networking.k8s.io
    kind: Gateway
    namespace: gateway-system
  to:
  - group: ""
    kind: Secret
    name: shared-tls  # Specific secret
```

### 8.3 Reference Certificate

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: gateway
  namespace: gateway-system
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: https
    protocol: HTTPS
    port: 443
    tls:
      mode: Terminate
      certificateRefs:
      - name: shared-tls
        namespace: certs  # Cross-namespace reference
```

---

## 9. Certificate Rotation

### 9.1 Automatic Renewal

cert-manager automatically renews certificates:

**Let's Encrypt certificates:**
- Valid for: 90 days
- Renewed at: 60 days (30 days before expiry)
- Automatic renewal: Yes

**Check renewal status:**

```bash
# Check certificate expiry
kubectl get certificate -A

# Detailed status
kubectl describe certificate -n demo demo-cert

# Check when last renewed
kubectl get secret demo-tls -n demo -o jsonpath='{.metadata.annotations}'
```

### 9.2 Force Renewal

```bash
# Delete secret to force renewal
kubectl delete secret demo-tls -n demo

# cert-manager will automatically recreate it

# Or use annotation
kubectl annotate certificate demo-cert -n demo \
  cert-manager.io/issue-temporary-certificate="true" --overwrite
```

### 9.3 Monitor Certificate Expiry

```bash
# Get expiry date of all certificates
for ns in $(kubectl get namespaces -o jsonpath='{.items[*].metadata.name}'); do
  for cert in $(kubectl get certificates -n $ns -o jsonpath='{.items[*].metadata.name}'); do
    expiry=$(kubectl get certificate $cert -n $ns -o jsonpath='{.status.notAfter}')
    echo "$ns/$cert: expires $expiry"
  done
done
```

---

## 10. Production TLS Architecture

### 10.1 Best Practices

**Certificate Management:**
- Use wildcard certificates for multiple subdomains
- Store certificates in dedicated namespace
- Use ReferenceGrant for cross-namespace access
- Monitor expiry dates
- Test renewals in staging first

**Security:**
- Use Let's Encrypt production (not staging) for production
- Never commit TLS secrets to git
- Restrict access to certificate namespace
- Use strong TLS versions (TLS 1.2+)
- Configure secure cipher suites

**Automation:**
- Let cert-manager handle renewals
- Alert on certificate expiry
- Test certificate rotation regularly

### 10.2 Production Architecture Example

```
Namespaces:
├─ certs (certificates stored here)
│  ├─ wildcard-example-com-tls
│  ├─ wildcard-internal-tls
│  └─ api-example-com-tls
│
├─ gateway-system (Gateways here)
│  ├─ external-gateway (uses certs/*)
│  └─ internal-gateway (uses certs/*)
│
└─ Applications (reference Gateways)
   ├─ app1
   ├─ app2
   └─ app3
```

**ClusterIssuers:**

```yaml
# Production
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: admin@example.com
    privateKeySecretRef:
      name: letsencrypt-prod
    solvers:
    - dns01:
        route53:
          region: us-east-1
---
# Staging (for testing)
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-staging
spec:
  acme:
    server: https://acme-staging-v02.api.letsencrypt.org/directory
    email: admin@example.com
    privateKeySecretRef:
      name: letsencrypt-staging
    solvers:
    - dns01:
        route53:
          region: us-east-1
```

---

## 🎯 Key Takeaways

1. **TLS encrypts traffic** between client and Gateway
2. **cert-manager automates** certificate issuance and renewal
3. **HTTP-01 challenge** requires port 80, no wildcards
4. **DNS-01 challenge** supports wildcards, requires DNS API access
5. **Let's Encrypt is free** but rate-limited (50 certs/week)
6. **Certificates expire** - cert-manager auto-renews
7. **Cross-namespace certs** need ReferenceGrant
8. **Wildcard certs** cover multiple subdomains

---

**Next Module:** [Module 08: Advanced Traffic Management](../module-08-traffic-management/README.md)
