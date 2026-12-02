# Module 06: Advanced HTTP Routing

## 🎯 Learning Objectives

Master all advanced routing capabilities:
- Header-based routing
- Query parameter routing
- HTTP method routing
- Request/response header modification
- HTTP redirects and URL rewrites
- Traffic splitting with weights
- Request timeouts and retries
- gRPC routing basics

## 📋 Table of Contents

1. [Header-Based Routing](#1-header-based-routing)
2. [Query Parameter Routing](#2-query-parameter-routing)
3. [HTTP Method Routing](#3-http-method-routing)
4. [Request Modification](#4-request-modification)
5. [Response Modification](#5-response-modification)
6. [HTTP Redirects](#6-http-redirects)
7. [URL Rewrites](#7-url-rewrites)
8. [Traffic Splitting](#8-traffic-splitting)
9. [Timeouts and Retries](#9-timeouts-and-retries)
10. [Traffic Mirroring](#10-traffic-mirroring)

---

## 1. Header-Based Routing

### 1.1 Use Cases

- **A/B Testing:** Route based on user segment
- **API Versioning:** Route based on API version header
- **Canary Testing:** Route specific users to canary
- **Mobile vs Web:** Different backends based on User-Agent

### 1.2 Exact Header Match

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: header-route
  namespace: demo
spec:
  parentRefs:
  - name: gateway
  
  hostnames:
  - "app.example.com"
  
  rules:
  # Route requests with header "version: v2" to v2 service
  - matches:
    - headers:
      - type: Exact
        name: version
        value: v2
    backendRefs:
    - name: app-v2-service
      port: 80
  
  # Default route (no header or different value)
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: app-v1-service
      port: 80
```

**Test:**

```bash
# Request goes to v1 (no header)
curl http://app.example.com

# Request goes to v2 (with header)
curl -H "version: v2" http://app.example.com

# Request goes to v1 (different value)
curl -H "version: v1" http://app.example.com
```

### 1.3 Multiple Header Conditions

```yaml
rules:
- matches:
  - headers:
    - name: user-segment
      value: beta
    - name: api-version
      value: "2"
  backendRefs:
  - name: beta-v2-service
    port: 80
```

**Note:** ALL headers must match (AND logic).

### 1.4 User-Agent Based Routing

```yaml
rules:
# Mobile users → mobile-optimized service
- matches:
  - headers:
    - type: RegularExpression
      name: User-Agent
      value: ".*Mobile.*"
  backendRefs:
  - name: mobile-service
    port: 80

# Desktop users → standard service
- matches:
  - path:
      type: PathPrefix
      value: "/"
  backendRefs:
  - name: web-service
    port: 80
```

---

## 2. Query Parameter Routing

### 2.1 Use Cases

- **Beta Features:** `?beta=true` → beta service
- **Testing:** `?debug=1` → debug-enabled service
- **Region Selection:** `?region=us-east` → regional service

### 2.2 Exact Query Match

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: query-route
  namespace: demo
spec:
  parentRefs:
  - name: gateway
  
  rules:
  # Requests with ?beta=true → beta service
  - matches:
    - queryParams:
      - type: Exact
        name: beta
        value: "true"
    backendRefs:
    - name: beta-service
      port: 80
  
  # Default
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: stable-service
      port: 80
```

**Test:**

```bash
# Goes to stable
curl http://app.example.com/users

# Goes to beta
curl http://app.example.com/users?beta=true

# Goes to stable (different value)
curl http://app.example.com/users?beta=false
```

### 2.3 Multiple Query Parameters

```yaml
rules:
- matches:
  - queryParams:
    - name: beta
      value: "true"
    - name: version
      value: "2"
  backendRefs:
  - name: beta-v2-service
    port: 80
```

**Test:**

```bash
# Must have both parameters
curl "http://app.example.com?beta=true&version=2"
```

---

## 3. HTTP Method Routing

### 3.1 Use Cases

- **Read/Write Separation:** GET → read replicas, POST → primary
- **Different Handlers:** GET/POST → app service, DELETE → admin service
- **API Versioning:** Different services per method

### 3.2 Method-Based Routing

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: method-route
  namespace: demo
spec:
  parentRefs:
  - name: gateway
  
  hostnames:
  - "api.example.com"
  
  rules:
  # GET requests → read service
  - matches:
    - path:
        type: PathPrefix
        value: "/api"
      method: GET
    backendRefs:
    - name: read-service
      port: 80
  
  # POST/PUT/PATCH → write service
  - matches:
    - path:
        type: PathPrefix
        value: "/api"
      method: POST
    - path:
        type: PathPrefix
        value: "/api"
      method: PUT
    - path:
        type: PathPrefix
        value: "/api"
      method: PATCH
    backendRefs:
    - name: write-service
      port: 80
  
  # DELETE → admin service
  - matches:
    - path:
        type: PathPrefix
        value: "/api"
      method: DELETE
    backendRefs:
    - name: admin-service
      port: 80
```

**Test:**

```bash
# Goes to read-service
curl -X GET http://api.example.com/api/users

# Goes to write-service
curl -X POST http://api.example.com/api/users -d '{"name":"John"}'

# Goes to admin-service
curl -X DELETE http://api.example.com/api/users/123
```

---

## 4. Request Modification

### 4.1 Add Request Headers

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: add-headers-route
  namespace: demo
spec:
  parentRefs:
  - name: gateway
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    
    filters:
    - type: RequestHeaderModifier
      requestHeaderModifier:
        add:
        - name: X-Custom-Header
          value: custom-value
        - name: X-Gateway
          value: gateway-api
        - name: X-Request-ID
          value: "%REQ_ID%"  # Implementation-specific
    
    backendRefs:
    - name: app-service
      port: 80
```

**Use Cases:**
- Add authentication tokens
- Add request tracking IDs
- Add source identifiers
- Add metadata for backend

### 4.2 Set Request Headers (Overwrite)

```yaml
filters:
- type: RequestHeaderModifier
  requestHeaderModifier:
    set:
    - name: Host
      value: internal-service.local
    - name: X-Forwarded-Proto
      value: https
```

**Use Cases:**
- Override Host header for backend
- Set security headers
- Normalize headers

### 4.3 Remove Request Headers

```yaml
filters:
- type: RequestHeaderModifier
  requestHeaderModifier:
    remove:
    - X-Internal-Header
    - X-Debug-Token
    - Cookie  # Remove all cookies
```

**Use Cases:**
- Remove internal headers before backend
- Strip sensitive information
- Clean up headers

### 4.4 Combined Header Modification

```yaml
filters:
- type: RequestHeaderModifier
  requestHeaderModifier:
    add:
    - name: X-Gateway
      value: gateway-api
    set:
    - name: X-Forwarded-Proto
      value: https
    remove:
    - X-Internal-Debug
```

---

## 5. Response Modification

### 5.1 Add Response Headers

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: response-headers-route
  namespace: demo
spec:
  parentRefs:
  - name: gateway
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    
    filters:
    - type: ResponseHeaderModifier
      responseHeaderModifier:
        add:
        - name: X-Server
          value: gateway-api
        - name: X-Frame-Options
          value: DENY
        - name: X-Content-Type-Options
          value: nosniff
        - name: Strict-Transport-Security
          value: max-age=31536000
    
    backendRefs:
    - name: app-service
      port: 80
```

**Use Cases:**
- Add security headers (HSTS, CSP, etc.)
- Add caching headers
- Add server identification
- Add CORS headers

### 5.2 Remove Response Headers

```yaml
filters:
- type: ResponseHeaderModifier
  responseHeaderModifier:
    remove:
    - Server  # Hide server version
    - X-Powered-By  # Hide framework info
    - X-Internal-Version
```

**Use Cases:**
- Remove sensitive server information
- Strip internal headers
- Clean up response

---

## 6. HTTP Redirects

### 6.1 HTTP to HTTPS Redirect

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: http-to-https-redirect
  namespace: demo
spec:
  parentRefs:
  - name: gateway
    sectionName: http  # Attach to HTTP listener
  
  hostnames:
  - "app.example.com"
  
  rules:
  - filters:
    - type: RequestRedirect
      requestRedirect:
        scheme: https
        statusCode: 301  # Permanent redirect
```

**Test:**

```bash
curl -I http://app.example.com
# HTTP/1.1 301 Moved Permanently
# Location: https://app.example.com
```

### 6.2 Path Redirect

```yaml
rules:
# Redirect /old-path to /new-path
- matches:
  - path:
      type: PathPrefix
      value: "/old-path"
  filters:
  - type: RequestRedirect
    requestRedirect:
      path:
        type: ReplaceFullPath
        replaceFullPath: "/new-path"
      statusCode: 301
```

**Test:**

```bash
curl -I http://app.example.com/old-path
# Location: http://app.example.com/new-path
```

### 6.3 Domain Redirect

```yaml
rules:
# Redirect old domain to new domain
- matches:
  - path:
      type: PathPrefix
      value: "/"
  filters:
  - type: RequestRedirect
    requestRedirect:
      hostname: new-domain.example.com
      statusCode: 301
```

### 6.4 Add Port to Redirect

```yaml
requestRedirect:
  scheme: https
  hostname: app.example.com
  port: 8443
```

---

## 7. URL Rewrites

### 7.1 Strip Path Prefix

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: path-rewrite-route
  namespace: demo
spec:
  parentRefs:
  - name: gateway
  
  rules:
  # /api/v1/* → /* to backend
  - matches:
    - path:
        type: PathPrefix
        value: "/api/v1"
    
    filters:
    - type: URLRewrite
      urlRewrite:
        path:
          type: ReplacePrefixMatch
          replacePrefixMatch: "/"
    
    backendRefs:
    - name: api-service
      port: 80
```

**How it works:**

```
Client request:    GET /api/v1/users
After rewrite:     GET /users → api-service
```

### 7.2 Replace Full Path

```yaml
filters:
- type: URLRewrite
  urlRewrite:
    path:
      type: ReplaceFullPath
      replaceFullPath: "/v2/api/users"
```

**How it works:**

```
Client request:    GET /users
After rewrite:     GET /v2/api/users → backend
```

### 7.3 Rewrite Hostname

```yaml
filters:
- type: URLRewrite
  urlRewrite:
    hostname: internal-service.cluster.local
```

**Use Case:** Route to internal service with different hostname.

---

## 8. Traffic Splitting

### 8.1 Weighted Backend Routing (Canary)

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: canary-route
  namespace: demo
spec:
  parentRefs:
  - name: gateway
  
  hostnames:
  - "app.example.com"
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    
    backendRefs:
    # 90% traffic to stable
    - name: app-stable-service
      port: 80
      weight: 90
    
    # 10% traffic to canary
    - name: app-canary-service
      port: 80
      weight: 10
```

**Test:**

```bash
# Run 100 requests
for i in {1..100}; do
  curl -s http://app.example.com | grep "version"
done | sort | uniq -c

# Expected output:
# ~90 stable
# ~10 canary
```

### 8.2 Progressive Canary Rollout

**Step 1: 90/10 split**

```yaml
backendRefs:
- name: stable
  port: 80
  weight: 90
- name: canary
  port: 80
  weight: 10
```

**Step 2: 75/25 split**

```bash
kubectl apply -f - <<EOF
# Update weights
backendRefs:
- name: stable
  port: 80
  weight: 75
- name: canary
  port: 80
  weight: 25
EOF
```

**Step 3: 50/50**

**Step 4: 25/75**

**Step 5: 0/100 (complete)**

```yaml
backendRefs:
- name: canary  # Now promoted to stable
  port: 80
  weight: 100
```

### 8.3 Multi-Backend Splitting

```yaml
backendRefs:
- name: service-a
  port: 80
  weight: 50
- name: service-b
  port: 80
  weight: 30
- name: service-c
  port: 80
  weight: 20
```

**Use Cases:**
- Load balancing across regions
- Testing multiple versions
- Gradual migrations

---

## 9. Timeouts and Retries

### 9.1 Request Timeout

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: timeout-route
  namespace: demo
spec:
  parentRefs:
  - name: gateway
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    
    timeouts:
      request: 30s  # Overall request timeout
      backendRequest: 25s  # Backend-specific timeout
    
    backendRefs:
    - name: app-service
      port: 80
```

**Field Explanations:**

- **`request`**: Total time for the entire request (includes retries)
- **`backendRequest`**: Time for a single backend request

### 9.2 Retry Policy

**Note:** Retry policy support varies by implementation. Check your Gateway API controller documentation.

```yaml
# Example (implementation-specific)
rules:
- matches:
  - path:
      type: PathPrefix
      value: "/api"
  
  retry:
    attempts: 3
    backoff: 1s
    conditions:
    - 5xx
    - reset
    - retriable-status-codes
  
  backendRefs:
  - name: api-service
    port: 80
```

---

## 10. Traffic Mirroring

### 10.1 Concept

Send copy of production traffic to test environment:

```
Production Traffic
       │
       ├──────────────┐
       │              │
       ▼              ▼ (mirrored)
   Production      Test
   Service         Service
       │
       └─→ Response to client (only from production)
```

### 10.2 Configuration

**Note:** Traffic mirroring support varies. AWS Gateway API Controller may not support this yet. Check documentation.

```yaml
# Example (if supported)
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: mirror-route
  namespace: demo
spec:
  parentRefs:
  - name: gateway
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    
    filters:
    - type: RequestMirror
      requestMirror:
        backendRef:
          name: test-service
          port: 80
    
    backendRefs:
    - name: production-service
      port: 80
```

**Use Cases:**
- Testing new version with production traffic
- Load testing with real traffic patterns
- Debugging with production data

---

## 🎯 Key Takeaways

1. **Header-based routing** enables A/B testing and versioning
2. **Query parameters** provide feature flags and testing
3. **Method routing** enables read/write separation
4. **Request/response modification** adds security and metadata
5. **Redirects** handle HTTP→HTTPS and domain changes
6. **URL rewrites** clean paths for backends
7. **Traffic splitting** enables canary deployments
8. **Timeouts** prevent hanging requests
9. **Traffic mirroring** enables safe testing

## 📝 Lab Exercises

1. **A/B Testing**: Route 50% users to v1, 50% to v2
2. **Canary Deployment**: Progressive rollout 10%→25%→50%→100%
3. **Mobile/Desktop**: Different backends based on User-Agent
4. **Security Headers**: Add HSTS, CSP headers to responses
5. **Path Rewrite**: Strip `/api/v1` prefix before backend

---

**Next Module:** [Module 07: TLS, SSL, and Certificate Management](../module-07-tls-certificates/README.md)
