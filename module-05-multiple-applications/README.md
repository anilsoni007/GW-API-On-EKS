# Module 05: Hosting Multiple Applications on One Gateway

## 🎯 Learning Objectives

By the end of this module, you will:
- Configure multiple applications on a single Gateway
- Implement host-based routing for multiple domains
- Implement path-based routing within a domain
- Configure cross-namespace routing with ReferenceGrant
- Design shared vs dedicated Gateway architectures
- Understand multi-tenant Gateway patterns

## 📚 Prerequisites

- Completed Module 04
- Working Gateway from Module 04
- Understanding of HTTPRoute basics

## 📋 Table of Contents

1. [Why Multiple Applications on One Gateway](#1-why-multiple-applications-on-one-gateway)
2. [Host-Based Routing](#2-host-based-routing)
3. [Path-Based Routing](#3-path-based-routing)
4. [Multi-Namespace Routing](#4-multi-namespace-routing)
5. [Multiple Gateways](#5-multiple-gateways)
6. [Architecture Patterns](#6-architecture-patterns)
7. [Enterprise Scenario](#7-enterprise-scenario)

---

## 1. Why Multiple Applications on One Gateway

### 1.1 The Problem

With traditional LoadBalancer Services:

```
Application 1 → LoadBalancer Service → AWS NLB → $20/month
Application 2 → LoadBalancer Service → AWS NLB → $20/month
Application 3 → LoadBalancer Service → AWS NLB → $20/month
Application 4 → LoadBalancer Service → AWS NLB → $20/month
Application 5 → LoadBalancer Service → AWS NLB → $20/month

Total: 5 × $20 = $100/month + data processing fees
```

### 1.2 The Solution: Shared Gateway

```
                  Single Gateway
                       │
        ┌──────────────┼──────────────┐
        │              │              │
   app1.com       app2.com        app3.com
   app4.com       app5.com
   
   Cost: 1 × $20 = $20/month
   Savings: $80/month (80%)
```

### 1.3 Benefits

**Cost Savings:**
- One load balancer for many applications
- Significant monthly savings

**Operational Simplicity:**
- Single point of configuration
- Centralized TLS management
- Unified monitoring

**Flexibility:**
- Applications in different namespaces
- Different teams manage their routes
- Shared infrastructure

---

## 2. Host-Based Routing

### 2.1 Concept

Route requests based on the HTTP Host header:

```
Request: http://app1.example.com → Service A
Request: http://app2.example.com → Service B
Request: http://api.example.com  → Service C
```

### 2.2 Deploy Multiple Applications

**Create namespaces:**

```bash
kubectl create namespace app1
kubectl create namespace app2
kubectl create namespace app3
```

**Application 1:**

```yaml
# manifests/app1-deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app1
  namespace: app1
spec:
  replicas: 2
  selector:
    matchLabels:
      app: app1
  template:
    metadata:
      labels:
        app: app1
    spec:
      containers:
      - name: nginx
        image: nginxdemos/hello:latest
        ports:
        - containerPort: 8080
        env:
        - name: APP_NAME
          value: "Application 1"
---
apiVersion: v1
kind: Service
metadata:
  name: app1-service
  namespace: app1
spec:
  selector:
    app: app1
  ports:
  - port: 80
    targetPort: 8080
```

**Application 2:**

```yaml
# manifests/app2-deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app2
  namespace: app2
spec:
  replicas: 2
  selector:
    matchLabels:
      app: app2
  template:
    metadata:
      labels:
        app: app2
    spec:
      containers:
      - name: nginx
        image: nginxdemos/hello:latest
        ports:
        - containerPort: 8080
        env:
        - name: APP_NAME
          value: "Application 2"
---
apiVersion: v1
kind: Service
metadata:
  name: app2-service
  namespace: app2
spec:
  selector:
    app: app2
  ports:
  - port: 80
    targetPort: 8080
```

**Application 3:**

```yaml
# manifests/app3-deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app3
  namespace: app3
spec:
  replicas: 2
  selector:
    matchLabels:
      app: app3
  template:
    metadata:
      labels:
        app: app3
    spec:
      containers:
      - name: nginx
        image: nginxdemos/hello:latest
        ports:
        - containerPort: 8080
        env:
        - name: APP_NAME
          value: "Application 3"
---
apiVersion: v1
kind: Service
metadata:
  name: app3-service
  namespace: app3
spec:
  selector:
    app: app3
  ports:
  - port: 80
    targetPort: 8080
```

**Apply:**

```bash
kubectl apply -f manifests/app1-deployment.yaml
kubectl apply -f manifests/app2-deployment.yaml
kubectl apply -f manifests/app3-deployment.yaml

# Verify
kubectl get pods -n app1
kubectl get pods -n app2
kubectl get pods -n app3
```

### 2.3 Create Shared Gateway

**Gateway in dedicated namespace:**

```yaml
# manifests/shared-gateway.yaml
apiVersion: v1
kind: Namespace
metadata:
  name: gateway-system
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: shared-gateway
  namespace: gateway-system
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: All  # Allow routes from any namespace
```

**Apply:**

```bash
kubectl apply -f manifests/shared-gateway.yaml

# Wait for Gateway to be Programmed
kubectl get gateway -n gateway-system shared-gateway -w

# Get ALB hostname
ALB_HOSTNAME=$(kubectl get gateway -n gateway-system shared-gateway -o jsonpath='{.status.addresses[0].value}')
echo "ALB: $ALB_HOSTNAME"
```

### 2.4 Create HTTPRoutes for Each Application

**HTTPRoute for App1:**

```yaml
# manifests/app1-route.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app1-route
  namespace: app1
spec:
  parentRefs:
  - name: shared-gateway
    namespace: gateway-system
  
  hostnames:
  - "app1.example.com"
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: app1-service
      port: 80
```

**HTTPRoute for App2:**

```yaml
# manifests/app2-route.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app2-route
  namespace: app2
spec:
  parentRefs:
  - name: shared-gateway
    namespace: gateway-system
  
  hostnames:
  - "app2.example.com"
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: app2-service
      port: 80
```

**HTTPRoute for App3:**

```yaml
# manifests/app3-route.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app3-route
  namespace: app3
spec:
  parentRefs:
  - name: shared-gateway
    namespace: gateway-system
  
  hostnames:
  - "api.example.com"
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: app3-service
      port: 80
```

**Apply all routes:**

```bash
kubectl apply -f manifests/app1-route.yaml
kubectl apply -f manifests/app2-route.yaml
kubectl apply -f manifests/app3-route.yaml

# Verify all routes are Accepted
kubectl get httproute -A

# Check Gateway shows 3 attached routes
kubectl get gateway -n gateway-system shared-gateway -o yaml | grep attachedRoutes
```

### 2.5 Test Host-Based Routing

```bash
# Get ALB hostname
ALB_HOSTNAME=$(kubectl get gateway -n gateway-system shared-gateway -o jsonpath='{.status.addresses[0].value}')

# Test App1
curl -H "Host: app1.example.com" http://$ALB_HOSTNAME

# Test App2
curl -H "Host: app2.example.com" http://$ALB_HOSTNAME

# Test App3 (API)
curl -H "Host: api.example.com" http://$ALB_HOSTNAME

# Verify different apps respond
echo "Testing App1:"
curl -s -H "Host: app1.example.com" http://$ALB_HOSTNAME | grep -i "server name"

echo "Testing App2:"
curl -s -H "Host: app2.example.com" http://$ALB_HOSTNAME | grep -i "server name"

echo "Testing App3:"
curl -s -H "Host: api.example.com" http://$ALB_HOSTNAME | grep -i "server name"
```

### 2.6 Configure DNS

```bash
# If using Route 53
HOSTED_ZONE_ID="your-zone-id"

# Create DNS records pointing to ALB
for DOMAIN in app1.example.com app2.example.com api.example.com; do
  aws route53 change-resource-record-sets --hosted-zone-id $HOSTED_ZONE_ID --change-batch '{
    "Changes": [{
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "'$DOMAIN'",
        "Type": "A",
        "AliasTarget": {
          "HostedZoneId": "Z35SXDOTRQ7X7K",
          "DNSName": "'$ALB_HOSTNAME'",
          "EvaluateTargetHealth": false
        }
      }
    }]
  }'
done

# After DNS propagation, test
curl http://app1.example.com
curl http://app2.example.com
curl http://api.example.com
```

---

## 3. Path-Based Routing

### 3.1 Concept

Route requests based on URL path:

```
http://example.com/app1 → Service A
http://example.com/app2 → Service B
http://example.com/api  → Service C
```

### 3.2 Single HTTPRoute with Multiple Paths

```yaml
# manifests/path-based-route.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: path-based-route
  namespace: gateway-system
spec:
  parentRefs:
  - name: shared-gateway
  
  hostnames:
  - "example.com"
  
  rules:
  # Rule 1: /app1/* → app1-service
  - matches:
    - path:
        type: PathPrefix
        value: "/app1"
    backendRefs:
    - name: app1-service
      namespace: app1
      port: 80
  
  # Rule 2: /app2/* → app2-service
  - matches:
    - path:
        type: PathPrefix
        value: "/app2"
    backendRefs:
    - name: app2-service
      namespace: app2
      port: 80
  
  # Rule 3: /api/* → app3-service
  - matches:
    - path:
        type: PathPrefix
        value: "/api"
    backendRefs:
    - name: app3-service
      namespace: app3
      port: 80
  
  # Rule 4: Default / → app1-service
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: app1-service
      namespace: app1
      port: 80
```

**Note:** Cross-namespace backend refs require ReferenceGrant (see next section).

### 3.3 Path Matching Types

**PathPrefix:**

```yaml
path:
  type: PathPrefix
  value: "/api"

# Matches:
# /api
# /api/
# /api/users
# /api/v1/users

# Does NOT match:
# /apiv2  (no separator)
# /app/api
```

**Exact:**

```yaml
path:
  type: Exact
  value: "/api"

# Matches ONLY:
# /api

# Does NOT match:
# /api/
# /api/users
```

**RegularExpression** (implementation-specific):

```yaml
path:
  type: RegularExpression
  value: "^/api/v[0-9]+/.*"

# Matches:
# /api/v1/users
# /api/v2/products

# Not all implementations support this
```

### 3.4 Path Rewriting

Often you want to strip the path prefix:

```yaml
# manifests/path-rewrite-route.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: path-rewrite-route
  namespace: gateway-system
spec:
  parentRefs:
  - name: shared-gateway
  
  hostnames:
  - "example.com"
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/app1"
    
    filters:
    - type: URLRewrite
      urlRewrite:
        path:
          type: ReplacePrefixMatch
          replacePrefixMatch: "/"
    
    backendRefs:
    - name: app1-service
      namespace: app1
      port: 80
```

**How it works:**

```
Client request:    GET /app1/users
After rewrite:     GET /users → app1-service
```

---

## 4. Multi-Namespace Routing

### 4.1 The Challenge

HTTPRoute in `app1` namespace wants to route to Service in `app2` namespace:

```yaml
# This will FAIL without ReferenceGrant
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: cross-ns-route
  namespace: app1
spec:
  parentRefs:
  - name: shared-gateway
    namespace: gateway-system
  rules:
  - backendRefs:
    - name: app2-service
      namespace: app2  # Different namespace!
      port: 80
```

**Error:** `BackendRef to Service app2/app2-service not permitted by ReferenceGrant`

### 4.2 Solution: ReferenceGrant

ReferenceGrant allows cross-namespace references:

```yaml
# manifests/referencegrant.yaml
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: allow-app1-to-app2
  namespace: app2  # Grant lives in TARGET namespace
spec:
  from:
  - group: gateway.networking.k8s.io
    kind: HTTPRoute
    namespace: app1  # Allow HTTPRoutes from app1 namespace
  to:
  - group: ""
    kind: Service  # Allow references to Services
```

**Key Points:**
- ReferenceGrant lives in the **target** namespace (where Service lives)
- Grants permission **FROM** source namespace **TO** resources
- Must be explicit about which namespaces and resource types

**Apply:**

```bash
kubectl apply -f manifests/referencegrant.yaml

# Verify
kubectl get referencegrant -n app2

# Now the HTTPRoute will work
kubectl apply -f manifests/cross-ns-route.yaml
kubectl get httproute -n app1 cross-ns-route
```

### 4.3 Multiple ReferenceGrants

Allow multiple namespaces to access a shared service:

```yaml
# manifests/referencegrant-shared.yaml
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: allow-all-to-shared-service
  namespace: shared-services
spec:
  from:
  - group: gateway.networking.k8s.io
    kind: HTTPRoute
    namespace: app1
  - group: gateway.networking.k8s.io
    kind: HTTPRoute
    namespace: app2
  - group: gateway.networking.k8s.io
    kind: HTTPRoute
    namespace: app3
  to:
  - group: ""
    kind: Service
    name: shared-database-service  # Specific service name
```

### 4.4 Gateway Cross-Namespace References

HTTPRoute in one namespace referencing Gateway in another:

```yaml
# HTTPRoute in app1 namespace
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app1-route
  namespace: app1
spec:
  parentRefs:
  - name: shared-gateway
    namespace: gateway-system  # Cross-namespace!
  rules:
  - backendRefs:
    - name: app1-service
      port: 80
```

**This works if:**
- Gateway has `allowedRoutes.namespaces.from: All` (default)
- OR Gateway has matching namespace selector

**No ReferenceGrant needed** for Gateway → HTTPRoute relationship (controlled by allowedRoutes).

### 4.5 TLS Certificate Cross-Namespace

Gateway referencing Secret in different namespace:

```yaml
# Gateway in gateway-system namespace
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: shared-gateway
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
      - name: tls-cert
        namespace: cert-namespace  # Cross-namespace!
```

**Requires ReferenceGrant:**

```yaml
# manifests/referencegrant-cert.yaml
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: allow-gateway-to-cert
  namespace: cert-namespace  # Where Secret lives
spec:
  from:
  - group: gateway.networking.k8s.io
    kind: Gateway
    namespace: gateway-system
  to:
  - group: ""
    kind: Secret
    name: tls-cert  # Specific secret
```

---

## 5. Multiple Gateways

### 5.1 When to Use Multiple Gateways

**Use Cases:**

1. **Internal vs External:**
   - External Gateway: internet-facing
   - Internal Gateway: VPC-only

2. **Environment Separation:**
   - Dev Gateway
   - Staging Gateway
   - Production Gateway

3. **Team Separation:**
   - Team A Gateway
   - Team B Gateway

4. **Different Load Balancer Types:**
   - Gateway 1: Application Load Balancer (HTTP/HTTPS)
   - Gateway 2: Network Load Balancer (TCP/TLS)

### 5.2 External and Internal Gateways

**External Gateway:**

```yaml
# manifests/external-gateway.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: external-gateway
  namespace: gateway-system
  annotations:
    # AWS-specific: internet-facing
    service.beta.kubernetes.io/aws-load-balancer-scheme: internet-facing
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: http
    protocol: HTTP
    port: 80
  - name: https
    protocol: HTTPS
    port: 443
    tls:
      mode: Terminate
      certificateRefs:
      - name: external-cert
```

**Internal Gateway:**

```yaml
# manifests/internal-gateway.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: internal-gateway
  namespace: gateway-system
  annotations:
    # AWS-specific: internal
    service.beta.kubernetes.io/aws-load-balancer-scheme: internal
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: http
    protocol: HTTP
    port: 80
```

### 5.3 One HTTPRoute, Multiple Gateways

HTTPRoute can attach to multiple Gateways:

```yaml
# manifests/multi-gateway-route.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app-route
  namespace: app1
spec:
  parentRefs:
  - name: external-gateway
    namespace: gateway-system
  - name: internal-gateway
    namespace: gateway-system
  
  hostnames:
  - "app.example.com"
  
  rules:
  - backendRefs:
    - name: app-service
      port: 80
```

**Use Case:**
- Application accessible from both internet and VPC
- Same routing rules for both
- Different DNS records point to different ALBs

---

## 6. Architecture Patterns

### 6.1 Pattern 1: Shared Gateway (Recommended for Most)

```
                  shared-gateway
                  (gateway-system)
                        │
        ┌───────────────┼───────────────┐
        │               │               │
   HTTPRoute       HTTPRoute       HTTPRoute
   (app1)          (app2)          (app3)
        │               │               │
   app1-service    app2-service    app3-service
```

**Pros:**
- ✅ Cost-effective (one ALB)
- ✅ Centralized management
- ✅ Shared TLS certificates
- ✅ Unified monitoring

**Cons:**
- ❌ Single point of failure
- ❌ Noisy neighbor potential
- ❌ Requires coordination

**When to use:**
- Small to medium deployments
- Trusted teams
- Cost is priority

### 6.2 Pattern 2: Per-Team Gateways

```
team-a-gateway          team-b-gateway
(team-a-ns)            (team-b-ns)
      │                       │
      │                       │
  HTTPRoute              HTTPRoute
  (team-a-ns)            (team-b-ns)
      │                       │
  team-a-service         team-b-service
```

**Pros:**
- ✅ Team isolation
- ✅ Independent management
- ✅ No cross-team dependencies
- ✅ Blast radius limited

**Cons:**
- ❌ Higher cost (multiple ALBs)
- ❌ Duplicate configuration
- ❌ More infrastructure to manage

**When to use:**
- Large organizations
- Strict team boundaries
- Different security requirements

### 6.3 Pattern 3: Environment-Based Gateways

```
dev-gateway     staging-gateway     prod-gateway
     │                │                   │
 dev-routes      staging-routes      prod-routes
```

**Pros:**
- ✅ Clear environment separation
- ✅ Different policies per environment
- ✅ Safe testing in dev/staging

**Cons:**
- ❌ More infrastructure
- ❌ Configuration duplication

**When to use:**
- Multiple environments in same cluster
- Different security/compliance requirements

### 6.4 Pattern 4: Hybrid (Recommended for Enterprise)

```
            Platform Team Manages
                    │
        ┌───────────┴───────────┐
        │                       │
  external-gateway        internal-gateway
  (internet-facing)       (VPC-only)
        │                       │
    ┌───┴───┐              ┌────┴────┐
    │       │              │         │
HTTPRoute HTTPRoute   HTTPRoute  HTTPRoute
(public)  (public)   (private)  (private)
```

**Pros:**
- ✅ Security (separate internal/external)
- ✅ Cost-effective (two ALBs vs many)
- ✅ Flexible routing

---

## 7. Enterprise Scenario

### 7.1 Scenario Requirements

**Company:** E-commerce platform
**Teams:** 4 teams
**Applications:** 7 applications
**Domains:** example.com

**Applications:**
1. **shop.example.com** - Customer-facing shop (team-ecommerce)
2. **api.example.com** - Public API (team-platform)
3. **admin.example.com** - Admin panel (team-operations)
4. **analytics.example.com** - Analytics dashboard (team-analytics)
5. **payments.example.com** - Payment processing (team-payments)
6. **internal-api.internal** - Internal APIs (team-platform)
7. **monitoring.internal** - Monitoring tools (team-operations)

**Requirements:**
- Public apps: 1-5 (internet-accessible)
- Internal apps: 6-7 (VPC-only)
- TLS for all public apps
- Path-based routing for some apps

### 7.2 Architecture Design

```
Internet                      VPC Only
   │                             │
   ▼                             ▼
external-gateway          internal-gateway
   │                             │
   ├─ shop.example.com           ├─ internal-api.internal
   ├─ api.example.com            └─ monitoring.internal
   ├─ admin.example.com
   ├─ analytics.example.com
   └─ payments.example.com
```

### 7.3 Implementation

**Namespaces:**

```bash
kubectl create namespace gateway-system
kubectl create namespace team-ecommerce
kubectl create namespace team-platform
kubectl create namespace team-operations
kubectl create namespace team-analytics
kubectl create namespace team-payments
```

**External Gateway:**

```yaml
# manifests/enterprise-external-gateway.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: external-gateway
  namespace: gateway-system
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: All
  - name: https
    protocol: HTTPS
    port: 443
    tls:
      mode: Terminate
      certificateRefs:
      - name: wildcard-cert
        namespace: gateway-system
    allowedRoutes:
      namespaces:
        from: All
```

**Shop HTTPRoute:**

```yaml
# manifests/shop-route.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: shop-route
  namespace: team-ecommerce
spec:
  parentRefs:
  - name: external-gateway
    namespace: gateway-system
    sectionName: https
  
  hostnames:
  - "shop.example.com"
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: shop-service
      port: 80
```

**API HTTPRoute (with path-based routing):**

```yaml
# manifests/api-route.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: api-route
  namespace: team-platform
spec:
  parentRefs:
  - name: external-gateway
    namespace: gateway-system
    sectionName: https
  
  hostnames:
  - "api.example.com"
  
  rules:
  # /v1/* → v1-service
  - matches:
    - path:
        type: PathPrefix
        value: "/v1"
    backendRefs:
    - name: api-v1-service
      port: 80
  
  # /v2/* → v2-service
  - matches:
    - path:
        type: PathPrefix
        value: "/v2"
    backendRefs:
    - name: api-v2-service
      port: 80
```

**Apply all:**

```bash
kubectl apply -f manifests/enterprise-external-gateway.yaml
kubectl apply -f manifests/shop-route.yaml
kubectl apply -f manifests/api-route.yaml
# ... apply other routes

# Verify
kubectl get gateway -n gateway-system
kubectl get httproute -A
```

---

## 🎯 Key Takeaways

1. **One Gateway can serve many applications:**
   - Significant cost savings
   - Centralized management
   - Flexible routing

2. **Host-based routing = different domains:**
   - app1.example.com → Service A
   - app2.example.com → Service B

3. **Path-based routing = different paths:**
   - example.com/app1 → Service A
   - example.com/app2 → Service B

4. **Cross-namespace requires ReferenceGrant:**
   - HTTPRoute → Service in different namespace
   - Gateway → Secret in different namespace

5. **Choose architecture based on needs:**
   - Shared: cost-effective, simple
   - Per-team: isolation, independence
   - Hybrid: security, flexibility

---

**Next Module:** [Module 06: Advanced HTTP Routing](../module-06-advanced-routing/README.md)
