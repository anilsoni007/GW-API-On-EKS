# Module 01: Understanding the Problem – Why Gateway API?

## 🎯 Learning Objectives

By the end of this module, you will understand:
- How Kubernetes exposes applications externally
- The evolution from Services → Ingress → Gateway API
- Why traditional Ingress has limitations
- What problems Gateway API solves
- The architectural differences between each approach

## 📚 Table of Contents

1. [Kubernetes Application Exposure Evolution](#1-kubernetes-application-exposure-evolution)
2. [Kubernetes Service Types](#2-kubernetes-service-types)
3. [The Kubernetes Ingress API](#3-the-kubernetes-ingress-api)
4. [Ingress Controllers Deep Dive](#4-ingress-controllers-deep-dive)
5. [Limitations of Traditional Ingress](#5-limitations-of-traditional-ingress)
6. [Introduction to Gateway API](#6-introduction-to-gateway-api)
7. [Architecture Comparison](#7-architecture-comparison)
8. [Gateway API Implementations](#8-gateway-api-implementations)

---

## 1. Kubernetes Application Exposure Evolution

### The Problem

You have applications running as Pods in Kubernetes. These applications need to be accessible:
- From other Pods within the cluster (East-West traffic)
- From external clients outside the cluster (North-South traffic)

### The Journey

```
2014: Kubernetes 1.0
  └─> Services (ClusterIP, NodePort, LoadBalancer)

2015: Kubernetes 1.2
  └─> Ingress API introduced

2015-2020: Ingress ecosystem grows
  └─> NGINX Ingress, Traefik, HAProxy, etc.
  └─> Each with custom annotations and features

2020-2023: Problems become apparent
  └─> Vendor lock-in
  └─> Limited expressiveness
  └─> No role separation
  └─> Extension through annotations

2020: Gateway API project begins

2023: Gateway API becomes GA (v1.0)
  └─> HTTPRoute, Gateway, GatewayClass stable
```

---

## 2. Kubernetes Service Types

### 2.1 ClusterIP Service

**What it does:**
- Creates a stable internal IP address within the cluster
- Load balances traffic across multiple Pod replicas
- Only accessible from within the cluster

**When to use:**
- Internal microservice communication
- Databases, caches, internal APIs
- Backend services that don't need external access

**How it works:**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: backend-service
spec:
  type: ClusterIP  # This is the default
  selector:
    app: backend
  ports:
    - protocol: TCP
      port: 80        # Service port
      targetPort: 8080 # Container port
```

**Architecture:**

```
┌─────────────────────────────────────────┐
│          Kubernetes Cluster             │
│                                         │
│  ┌──────────┐      ┌──────────────┐    │
│  │   Pod    │◄─────│   ClusterIP  │    │
│  │ backend  │      │   10.96.1.5  │    │
│  └──────────┘      └──────────────┘    │
│                           ▲             │
│  ┌──────────┐             │             │
│  │   Pod    │─────────────┘             │
│  │ backend  │                           │
│  └──────────┘                           │
│                                         │
└─────────────────────────────────────────┘
     ▲
     │ NOT accessible from outside
```

**How kube-proxy implements it:**

1. **iptables mode** (default):
   - kube-proxy programs iptables rules on each node
   - Rules intercept traffic to ClusterIP
   - Traffic is DNAT'd to actual Pod IPs

2. **IPVS mode**:
   - Uses Linux IPVS for load balancing
   - Better performance for large clusters
   - More load balancing algorithms

**Limitations:**
- ❌ Not accessible from outside the cluster
- ❌ No hostname-based routing
- ❌ No TLS termination
- ❌ No path-based routing

### 2.2 NodePort Service

**What it does:**
- Opens a specific port on ALL cluster nodes
- Forwards traffic from that port to the service
- Makes service accessible from outside the cluster

**When to use:**
- Development and testing
- Simple external access without load balancer
- Bare-metal clusters without cloud load balancers
- Direct node access scenarios

**How it works:**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: backend-service
spec:
  type: NodePort
  selector:
    app: backend
  ports:
    - protocol: TCP
      port: 80          # Service port
      targetPort: 8080  # Container port
      nodePort: 30080   # Port on each node (30000-32767)
```

**Architecture:**

```
                External Client
                      │
                      ▼
        ┌─────────────────────────────┐
        │  Node 1       Node 2        │
        │  :30080       :30080         │
        └────┬────────────┬────────────┘
             │            │
             ▼            ▼
        ┌─────────────────────────────────┐
        │      Kubernetes Cluster         │
        │                                 │
        │       ┌──────────────┐          │
        │       │   NodePort   │          │
        │       │   Service    │          │
        │       └──────┬───────┘          │
        │              │                  │
        │      ┌───────┴────────┐         │
        │      ▼                ▼         │
        │  ┌────────┐      ┌────────┐    │
        │  │  Pod   │      │  Pod   │    │
        │  │backend │      │backend │    │
        │  └────────┘      └────────┘    │
        └─────────────────────────────────┘
```

**How it works internally:**

1. kube-proxy on each node listens on the NodePort
2. Traffic arrives at NodeIP:NodePort
3. kube-proxy forwards to ClusterIP
4. ClusterIP load balances to Pods

**Limitations:**
- ❌ One service per port
- ❌ Port range limited (30000-32767)
- ❌ Need to track which NodePort maps to which service
- ❌ No hostname-based routing
- ❌ No TLS termination
- ❌ No path-based routing
- ❌ Clients need to know node IPs
- ❌ Not production-friendly

### 2.3 LoadBalancer Service

**What it does:**
- Provisions an external load balancer (cloud provider)
- Automatically creates NodePort and ClusterIP
- Provides a stable external IP/hostname
- Cloud controller manager provisions the load balancer

**When to use:**
- Production external access
- Cloud environments (AWS, GCP, Azure)
- When you need a stable external endpoint
- Simple applications without complex routing

**How it works:**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: backend-service
spec:
  type: LoadBalancer
  selector:
    app: backend
  ports:
    - protocol: TCP
      port: 80          # LoadBalancer port
      targetPort: 8080  # Container port
```

**Architecture (AWS EKS example):**

```
           External Client
                 │
                 ▼
        ┌─────────────────┐
        │   AWS NLB/CLB   │  ◄── Provisioned automatically
        │  a1b2c3.elb...  │
        └────────┬────────┘
                 │
                 ▼
        ┌──────────────────────────────┐
        │   Kubernetes Cluster (EKS)   │
        │                              │
        │   ┌────────────────────┐     │
        │   │ LoadBalancer Svc   │     │
        │   │  ClusterIP+NodePort│     │
        │   └─────────┬──────────┘     │
        │             │                │
        │      ┌──────┴──────┐         │
        │      ▼             ▼         │
        │  ┌───────┐     ┌───────┐    │
        │  │ Pod   │     │ Pod   │    │
        │  └───────┘     └───────┘    │
        └──────────────────────────────┘
```

**On AWS EKS:**
- Creates a Classic Load Balancer (CLB) by default
- Or Network Load Balancer (NLB) with annotations
- Or Application Load Balancer (ALB) with AWS Load Balancer Controller

**Limitations:**
- ❌ One load balancer per service (expensive!)
- ❌ No hostname-based routing
- ❌ No path-based routing
- ❌ Limited TLS configuration
- ❌ Cloud provider-specific annotations
- ❌ Cost: each service = one load balancer
- ❌ IP address management complexity

**Cost Example on AWS:**
```
Scenario: 10 microservices with LoadBalancer Service each

Cost = 10 services × $20/month = $200/month
Plus data processing charges

With Ingress/Gateway: 1 load balancer = $20/month
Savings: $180/month
```

---

## 3. The Kubernetes Ingress API

### 3.1 What is Ingress?

**Definition:**
Ingress is a Kubernetes API object that manages external access to services, typically HTTP/HTTPS. It provides:
- Host-based routing
- Path-based routing
- TLS termination
- Name-based virtual hosting

**The Innovation:**
Instead of one LoadBalancer per service, use ONE load balancer for MANY services.

### 3.2 Ingress Architecture

```
         External Client
               │
               ▼
      ┌─────────────────┐
      │  Load Balancer  │  ◄── Single cloud LB
      └────────┬────────┘
               │
               ▼
      ┌──────────────────────────────┐
      │   Kubernetes Cluster         │
      │                              │
      │  ┌────────────────────────┐  │
      │  │  Ingress Controller    │  │ ◄── Runs as Pod
      │  │  (NGINX/Traefik/etc)   │  │
      │  └───────┬────────────────┘  │
      │          │                   │
      │          │ Reads Ingress     │
      │          │ resources         │
      │          ▼                   │
      │  ┌──────────────┐            │
      │  │   Ingress    │            │ ◄── Kubernetes resource
      │  │   Resource   │            │
      │  └──────┬───────┘            │
      │         │                    │
      │    ┌────┴─────┬──────┐       │
      │    ▼          ▼      ▼       │
      │  Svc-A     Svc-B   Svc-C     │
      │    │          │      │       │
      │    ▼          ▼      ▼       │
      │  Pods       Pods   Pods      │
      └──────────────────────────────┘
```

### 3.3 Basic Ingress Example

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: example-ingress
spec:
  # Default backend (optional)
  defaultBackend:
    service:
      name: default-service
      port:
        number: 80
  
  # Routing rules
  rules:
  # Host-based routing
  - host: app1.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app1-service
            port:
              number: 80
  
  # Another host
  - host: app2.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app2-service
            port:
              number: 80
      
      # Path-based routing
      - path: /api
        pathType: Prefix
        backend:
          service:
            name: app2-api-service
            port:
              number: 8080
```

### 3.4 Ingress with TLS

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: tls-ingress
spec:
  tls:
  - hosts:
    - app1.example.com
    - app2.example.com
    secretName: tls-secret  # Kubernetes TLS Secret
  
  rules:
  - host: app1.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app1-service
            port:
              number: 80
```

### 3.5 Key Concepts

**Ingress Resource:**
- Declarative configuration (YAML)
- Stored in etcd like other Kubernetes objects
- Defines routing rules
- Does NOT implement routing itself

**Ingress Controller:**
- Actual implementation
- Runs as Pod(s) in the cluster
- Watches for Ingress resources
- Configures underlying proxy/load balancer
- Examples: NGINX, Traefik, HAProxy, Envoy

**Important:** Ingress is JUST an API specification. The controller does the actual work.

---

## 4. Ingress Controllers Deep Dive

### 4.1 What is an Ingress Controller?

An Ingress Controller is a specialized load balancer/reverse proxy that:

1. **Watches** Ingress resources in the Kubernetes API
2. **Translates** Ingress rules into proxy configuration
3. **Implements** routing, TLS termination, load balancing
4. **Updates** configuration dynamically when Ingress changes

### 4.2 NGINX Ingress Controller Architecture

**Components:**

```
┌──────────────────────────────────────────────────────┐
│              Kubernetes Cluster                       │
│                                                       │
│  ┌────────────────────────────────────────────────┐  │
│  │      NGINX Ingress Controller Pod              │  │
│  │                                                │  │
│  │  ┌──────────────────────────────────────────┐ │  │
│  │  │  nginx-ingress-controller (Go binary)    │ │  │
│  │  │                                          │ │  │
│  │  │  - Watches Ingress resources             │ │  │
│  │  │  - Watches Services/Endpoints            │ │  │
│  │  │  - Generates nginx.conf                  │ │  │
│  │  │  - Reloads NGINX                         │ │  │
│  │  └────────────┬─────────────────────────────┘ │  │
│  │               │                               │  │
│  │               ▼                               │  │
│  │  ┌──────────────────────────────────────────┐ │  │
│  │  │         NGINX (nginx process)            │ │  │
│  │  │                                          │ │  │
│  │  │  - Handles HTTP/HTTPS requests           │ │  │
│  │  │  - TLS termination                       │ │  │
│  │  │  - Load balancing                        │ │  │
│  │  │  - Proxy to backend Pods                 │ │  │
│  │  └──────────────────────────────────────────┘ │  │
│  └────────────────────────────────────────────────┘  │
│                        ▲                             │
│                        │                             │
│                        │ Port 80/443                 │
│               ┌────────┴─────────┐                   │
│               │  LoadBalancer    │                   │
│               │     Service      │                   │
│               └──────────────────┘                   │
└──────────────────────────────────────────────────────┘
```

**How it works:**

1. **Deployment:**
   ```bash
   kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.8.1/deploy/static/provider/cloud/deploy.yaml
   ```

2. **Controller starts:**
   - Connects to Kubernetes API
   - Starts watching Ingress resources
   - Starts watching Services and Endpoints
   - Starts NGINX process

3. **Ingress is created:**
   ```yaml
   apiVersion: networking.k8s.io/v1
   kind: Ingress
   metadata:
     name: my-app
   spec:
     rules:
     - host: app.example.com
       http:
         paths:
         - path: /
           pathType: Prefix
           backend:
             service:
               name: my-service
               port:
                 number: 80
   ```

4. **Controller detects the change:**
   - Kubernetes API notifies controller
   - Controller reads Ingress spec
   - Controller looks up Service endpoints
   - Controller generates nginx.conf

5. **Generated nginx.conf example:**
   ```nginx
   upstream my-service-80 {
       server 10.244.1.5:8080;  # Pod IP
       server 10.244.2.7:8080;  # Pod IP
       server 10.244.3.9:8080;  # Pod IP
   }

   server {
       listen 80;
       server_name app.example.com;

       location / {
           proxy_pass http://my-service-80;
           proxy_set_header Host $host;
           proxy_set_header X-Real-IP $remote_addr;
           proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
           proxy_set_header X-Forwarded-Proto $scheme;
       }
   }
   ```

6. **NGINX reloads:**
   - Controller triggers NGINX reload
   - New configuration takes effect
   - Zero downtime reload

### 4.3 Request Flow Through NGINX Ingress

```
Step 1: Client makes request
  │
  └─> https://app.example.com/users
       │
       ▼
Step 2: DNS resolution
  │
  └─> LoadBalancer IP: 52.1.2.3
       │
       ▼
Step 3: Reaches LoadBalancer Service
  │
  └─> Forwards to NGINX Ingress Controller Pod
       │
       ▼
Step 4: NGINX handles request
  │
  ├─> TLS termination (if HTTPS)
  ├─> Looks at Host header: app.example.com
  ├─> Matches Ingress rule
  └─> Looks at Path: /users
       │
       ▼
Step 5: Proxy to backend
  │
  └─> upstream my-service-80
       │
       ├─> Load balances across Pod IPs
       └─> Selects: 10.244.1.5:8080
            │
            ▼
Step 6: Reaches application Pod
  │
  └─> Application processes request
       │
       ▼
Step 7: Response flows back
  │
  └─> Pod → NGINX → LoadBalancer → Client
```

### 4.4 NGINX Ingress Controller Components

**1. Controller Binary (Go application):**
- Kubernetes client
- Watches API for changes
- Template engine for nginx.conf
- Configuration validation
- Metrics and monitoring

**2. NGINX Process:**
- HTTP/HTTPS server
- TLS termination
- Reverse proxy
- Load balancing
- Rate limiting, auth, etc.

**3. Configuration:**
- ConfigMap for global settings
- Ingress annotations for per-ingress settings
- TLS Secrets for certificates

**Example ConfigMap:**
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: ingress-nginx-controller
  namespace: ingress-nginx
data:
  use-forwarded-headers: "true"
  proxy-body-size: "100m"
  ssl-protocols: "TLSv1.2 TLSv1.3"
```

### 4.5 Other Popular Ingress Controllers

**Traefik:**
- Dynamic configuration
- Automatic Let's Encrypt
- Native Kubernetes support
- Built-in dashboard

**HAProxy Ingress:**
- High performance
- Advanced load balancing
- TCP/SSL passthrough
- Enterprise features

**Contour (Envoy-based):**
- Uses Envoy proxy
- Multi-team delegation
- Dynamic configuration
- Production-grade

**AWS ALB Ingress Controller:**
- Provisions AWS ALB
- Native AWS integration
- Target groups and listeners
- AWS-specific features

---

## 5. Limitations of Traditional Ingress

### 5.1 Limited Expressiveness

**Problem:** Ingress API is too simple for modern use cases.

**Examples of things you CAN'T do with standard Ingress:**

❌ **Header-based routing:**
```
Route requests with header "version: v2" to service-v2
Route requests with header "version: v1" to service-v1
```

❌ **Query parameter routing:**
```
Route requests with ?beta=true to beta-service
```

❌ **HTTP method-based routing:**
```
Route POST requests to write-service
Route GET requests to read-service
```

❌ **Traffic splitting/weighting:**
```
Send 90% traffic to stable-service
Send 10% traffic to canary-service
```

❌ **Request/response manipulation:**
```
Add header "X-Custom: value"
Remove header "X-Internal"
Modify response headers
```

❌ **Advanced retry policies**
❌ **Timeout configuration per route**
❌ **Circuit breaking**
❌ **Traffic mirroring**

### 5.2 Annotation Hell

**The Problem:**

Since the Ingress spec is limited, controllers use annotations for features:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: example
  annotations:
    # NGINX-specific
    nginx.ingress.kubernetes.io/rewrite-target: /
    nginx.ingress.kubernetes.io/ssl-redirect: "true"
    nginx.ingress.kubernetes.io/proxy-body-size: 100m
    nginx.ingress.kubernetes.io/rate-limit: "100"
    nginx.ingress.kubernetes.io/auth-type: basic
    nginx.ingress.kubernetes.io/auth-secret: basic-auth
    nginx.ingress.kubernetes.io/whitelist-source-range: 10.0.0.0/8
    nginx.ingress.kubernetes.io/configuration-snippet: |
      more_set_headers "X-Custom-Header: value";
```

**Problems:**

1. **Vendor Lock-in:**
   - Annotations are controller-specific
   - Switching controllers = rewriting all annotations
   - No portability between implementations

2. **No Validation:**
   - Typos in annotation names fail silently
   - Wrong values fail at runtime
   - No schema validation

3. **Limited Type Safety:**
   - Everything is a string
   - No structured configuration
   - Parsing errors at runtime

4. **Difficult to Maintain:**
   - Complex YAML with many annotations
   - Hard to understand what configuration does
   - Documentation scattered

5. **Example - Switching Controllers:**

   **NGINX annotations:**
   ```yaml
   nginx.ingress.kubernetes.io/rewrite-target: /
   nginx.ingress.kubernetes.io/ssl-redirect: "true"
   ```

   **Traefik annotations:**
   ```yaml
   traefik.ingress.kubernetes.io/rewrite-target: /
   traefik.ingress.kubernetes.io/redirect-entry-point: https
   ```

   **HAProxy annotations:**
   ```yaml
   haproxy.org/path-rewrite: /
   haproxy.org/ssl-redirect: "true"
   ```

   All doing the same thing, but completely incompatible!

### 5.3 TLS Certificate Management Problems

**Problem 1: No Certificate Ownership Model**

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app1-ingress
  namespace: team-a
spec:
  tls:
  - hosts:
    - app1.example.com
    secretName: tls-secret  # Where is this Secret?
```

**Questions:**
- Must the Secret be in the same namespace?
- Can team-a reference a Secret in namespace team-b?
- Who owns the certificate?
- Who manages renewal?

**Problem 2: Wildcard Certificate Sharing**

```
Scenario: You have *.example.com wildcard cert

team-a needs: app1.example.com
team-b needs: app2.example.com
team-c needs: api.example.com

How do you share the certificate?
- Copy Secret to each namespace? (duplication)
- Give everyone access to cert namespace? (security risk)
- Centralized Ingress management? (bottleneck)
```

**Problem 3: Certificate Renewal**

- Who is responsible for renewing certificates?
- How do you update Secrets atomically?
- What happens during cert rotation?
- No standard automation

### 5.4 No Role Separation

**The Problem:**

Ingress API doesn't distinguish between:
- Infrastructure team (manages load balancer, TLS)
- Platform team (manages routing policies)
- Application team (deploys apps)

**Example:**

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app-ingress
spec:
  ingressClassName: nginx  # Infrastructure concern
  tls:                     # Security concern
  - hosts:
    - app.example.com
    secretName: tls-cert   # Certificate management concern
  rules:                   # Application routing concern
  - host: app.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app-service
            port:
              number: 80
```

**All concerns mixed in one resource!**

**Problems:**
- Application developers need access to TLS configuration
- Or infrastructure team becomes bottleneck
- No clear ownership boundaries
- Security and compliance issues

### 5.5 Backend Protocol Limitations

**Problem:** Ingress assumes HTTP/HTTPS

**What you CAN'T do:**

❌ gRPC routing (requires HTTP/2 and specific headers)
❌ WebSocket with advanced routing
❌ TCP routing (non-HTTP protocols)
❌ UDP routing
❌ TLS passthrough with routing

**Workaround:** More annotations!

```yaml
metadata:
  annotations:
    nginx.ingress.kubernetes.io/backend-protocol: "GRPC"
    nginx.ingress.kubernetes.io/ssl-passthrough: "true"
```

### 5.6 Multi-Tenancy Challenges

**Scenario:** Multiple teams sharing a cluster

**Problems:**

1. **Gateway-level policies:**
   - How do you apply cluster-wide rate limiting?
   - How do you enforce security policies?
   - How do you implement cost allocation?

2. **Namespace isolation:**
   - Team A's Ingress shouldn't affect Team B
   - But they share the same Ingress Controller
   - No resource quotas or limits

3. **Priority and precedence:**
   - What happens when rules conflict?
   - No standard conflict resolution
   - First-come-first-served?

### 5.7 Limited Observability

**Problems:**

❌ No standard status conditions
❌ Limited error reporting
❌ No standard metrics
❌ Controller-specific monitoring

**Example:**

```yaml
status:
  loadBalancer:
    ingress:
    - ip: 52.1.2.3
```

**That's it!** No information about:
- Is routing working?
- Are backends healthy?
- Configuration errors?
- Certificate status?

### 5.8 Extension Challenges

**The Problem:**

Want to add features? Three bad options:

1. **Annotations** (we covered this)
2. **CRDs** (Custom Resource Definitions)
3. **Fork Ingress spec** (ecosystem fragmentation)

**CRD Approach:**

```yaml
# NGINX-specific CRD
apiVersion: k8s.nginx.org/v1
kind: VirtualServer
metadata:
  name: cafe
spec:
  host: cafe.example.com
  upstreams:
  - name: coffee
    service: coffee-svc
    port: 80
  routes:
  - path: /coffee
    action:
      pass: coffee
```

**Problem:** This is not portable! Vendor lock-in++

---

## 6. Introduction to Gateway API

### 6.1 What is Gateway API?

**Official Definition:**

Gateway API is a collection of Kubernetes API resources (CRDs) that provide:
- Dynamic infrastructure provisioning
- Expressive, extensible, role-oriented configuration
- Portable, vendor-neutral API
- Next-generation Ingress

**Key Insight:**

Gateway API is **NOT**:
- ❌ A proxy or load balancer
- ❌ A single implementation
- ❌ A replacement for all Ingress features immediately
- ❌ Incompatible with Ingress (they can coexist)

Gateway API **IS**:
- ✅ An API specification (like Ingress)
- ✅ A set of CRDs (Custom Resource Definitions)
- ✅ Implemented by multiple vendors
- ✅ Designed for modern Kubernetes networking
- ✅ Role-oriented and multi-tenant friendly

### 6.2 Core Design Principles

**1. Role-Oriented Design**

Different teams manage different resources:

```
Infrastructure Team
  └─> Manages: GatewayClass, Gateway
  └─> Concerns: Infrastructure, load balancer, TLS certs

Cluster Operators
  └─> Manages: Gateway
  └─> Concerns: Listeners, policies, security

Application Developers
  └─> Manages: HTTPRoute, GRPCRoute
  └─> Concerns: Routing, backends, app logic
```

**2. Portable**

Same configuration works across:
- NGINX Gateway Fabric
- Envoy Gateway
- Istio
- Traefik
- Cilium
- AWS Gateway Controller
- Google Cloud GKE Gateway
- Many others

**3. Expressive**

Built-in support for:
- Header-based routing
- Query parameter routing
- Weight-based traffic splitting
- Request/response modification
- Multiple backend services
- gRPC, TCP, TLS, UDP routing
- Cross-namespace references (with ReferenceGrant)

**4. Extensible**

Designed for extension:
- Policy Attachment framework
- Clear extension points
- No annotation hell
- Vendor-specific features possible without breaking portability

### 6.3 Gateway API Resources Overview

```
┌─────────────────────────────────────────────────────┐
│                 GatewayClass                        │
│  (Infrastructure Provider / Implementation)         │
│                                                     │
│  Examples: nginx, istio, envoy, cilium             │
└─────────────────┬───────────────────────────────────┘
                  │
                  │ references
                  ▼
┌─────────────────────────────────────────────────────┐
│                   Gateway                           │
│  (Load Balancer / Proxy Instance)                   │
│                                                     │
│  - Listeners (ports, protocols, TLS)               │
│  - Addresses (IPs, hostnames)                      │
│  - Cross-namespace routing policies                │
└─────────────────┬───────────────────────────────────┘
                  │
                  │ attached to
                  ▼
┌─────────────────────────────────────────────────────┐
│                 Routes                              │
│                                                     │
│  - HTTPRoute    (HTTP/HTTPS routing)               │
│  - GRPCRoute    (gRPC routing)                     │
│  - TCPRoute     (TCP routing)                      │
│  - TLSRoute     (TLS routing)                      │
│  - UDPRoute     (UDP routing)                      │
│                                                     │
│  Define: hostnames, paths, headers, backends       │
└─────────────────┬───────────────────────────────────┘
                  │
                  │ routes to
                  ▼
┌─────────────────────────────────────────────────────┐
│              Kubernetes Services                    │
│                                                     │
│  - Backend services (ClusterIP)                    │
│  - Pods                                            │
└─────────────────────────────────────────────────────┘
```

### 6.4 Gateway API vs Ingress - Quick Comparison

| Feature | Ingress | Gateway API |
|---------|---------|-------------|
| **Role Separation** | ❌ No | ✅ Yes (GatewayClass, Gateway, Route) |
| **Traffic Splitting** | ❌ No (annotations) | ✅ Yes (native weights) |
| **Header Routing** | ❌ No | ✅ Yes |
| **Query Param Routing** | ❌ No | ✅ Yes |
| **HTTP Method Routing** | ❌ No | ✅ Yes |
| **Request Modification** | ❌ Annotations | ✅ Native API |
| **Cross-namespace** | ❌ Limited | ✅ ReferenceGrant |
| **Protocol Support** | HTTP/HTTPS | HTTP/HTTPS/gRPC/TCP/TLS/UDP |
| **Portable** | ❌ Annotations vary | ✅ Standard API |
| **Validation** | ❌ Runtime | ✅ OpenAPI schema |
| **Status Reporting** | ❌ Limited | ✅ Rich conditions |
| **Extension Model** | Annotations | ✅ Policy Attachment |

### 6.5 Is Ingress Deprecated?

**Short Answer: NO**

**Long Answer:**

Ingress is **NOT deprecated**. It is:
- ✅ Still fully supported
- ✅ Still widely used
- ✅ Still receiving updates
- ✅ Perfectly fine for simple use cases

**When to use Ingress:**
- Simple HTTP/HTTPS routing
- Small clusters
- Teams comfortable with existing setup
- Don't need advanced features

**When to migrate to Gateway API:**
- Need advanced routing features
- Multi-tenant environments
- Role-based separation required
- Future-proof architecture
- Vendor portability important

**Migration Strategy:**
- Gradual migration possible
- Both can coexist
- No forced migration
- Evaluate based on needs

---

## 7. Architecture Comparison

### 7.1 Service Only Architecture

```
Scenario: 3 applications

┌─────────────────────────────────────────────┐
│          External Clients                   │
└────┬──────────────┬──────────────┬──────────┘
     │              │              │
     │              │              │
     ▼              ▼              ▼
┌─────────┐    ┌─────────┐    ┌─────────┐
│AWS NLB  │    │AWS NLB  │    │AWS NLB  │
│$20/mo   │    │$20/mo   │    │$20/mo   │
└────┬────┘    └────┬────┘    └────┬────┘
     │              │              │
     ▼              ▼              ▼
┌─────────────────────────────────────────────┐
│          Kubernetes Cluster                 │
│                                             │
│  ┌────────┐    ┌────────┐    ┌────────┐    │
│  │LoadBal │    │LoadBal │    │LoadBal │    │
│  │Service │    │Service │    │Service │    │
│  └───┬────┘    └───┬────┘    └───┬────┘    │
│      │             │             │          │
│      ▼             ▼             ▼          │
│   App-1         App-2         App-3        │
└─────────────────────────────────────────────┘

Cost: 3 × $20/month = $60/month
Routing: None
TLS: Limited
Management: Per-service configuration
```

### 7.2 Ingress Architecture

```
Scenario: Same 3 applications

┌─────────────────────────────────────────────┐
│          External Clients                   │
│                                             │
│  app1.example.com                           │
│  app2.example.com                           │
│  app3.example.com                           │
└─────────────────┬───────────────────────────┘
                  │
                  ▼
           ┌─────────────┐
           │  AWS NLB    │
           │  $20/mo     │
           └──────┬──────┘
                  │
                  ▼
┌──────────────────────────────────────────────┐
│          Kubernetes Cluster                  │
│                                              │
│  ┌────────────────────────────────────────┐  │
│  │      Ingress Controller (NGINX)        │  │
│  │                                        │  │
│  │  Reads: Ingress resources              │  │
│  │  Routes: Based on host + path          │  │
│  │  TLS: Terminates HTTPS                 │  │
│  └───┬─────────────┬──────────────┬───────┘  │
│      │             │              │          │
│      ▼             ▼              ▼          │
│  ┌────────┐   ┌────────┐    ┌────────┐      │
│  │Ingress │   │Ingress │    │Ingress │      │
│  │Resource│   │Resource│    │Resource│      │
│  └───┬────┘   └───┬────┘    └───┬────┘      │
│      │             │              │          │
│      ▼             ▼              ▼          │
│  ClusterIP    ClusterIP      ClusterIP      │
│      │             │              │          │
│      ▼             ▼              ▼          │
│   App-1         App-2          App-3        │
└──────────────────────────────────────────────┘

Cost: 1 × $20/month = $20/month
Routing: Host + Path
TLS: Yes
Management: Centralized
Limitations: Annotations, limited features
```

### 7.3 Gateway API Architecture

```
Scenario: Same 3 applications, multi-team

┌──────────────────────────────────────────────┐
│          External Clients                    │
│                                              │
│  app1.example.com (Team A)                   │
│  app2.example.com (Team B)                   │
│  api.example.com  (Team C)                   │
└─────────────────┬────────────────────────────┘
                  │
                  ▼
           ┌─────────────┐
           │  AWS NLB    │
           │  $20/mo     │
           └──────┬──────┘
                  │
                  ▼
┌──────────────────────────────────────────────────┐
│          Kubernetes Cluster                      │
│                                                  │
│  ┌────────────────────────────────────────────┐  │
│  │          GatewayClass                      │  │
│  │  (Infrastructure: AWS Gateway Controller)  │  │
│  │  Managed by: Platform Team                 │  │
│  └────────────────┬───────────────────────────┘  │
│                   │                              │
│                   ▼                              │
│  ┌────────────────────────────────────────────┐  │
│  │            Gateway                         │  │
│  │  Listeners:                                │  │
│  │    - Port 80 (HTTP)                        │  │
│  │    - Port 443 (HTTPS + TLS)                │  │
│  │  Managed by: Cluster Ops Team              │  │
│  └───┬─────────────┬──────────────┬───────────┘  │
│      │             │              │              │
│      │ Attached    │ Attached     │ Attached     │
│      │             │              │              │
│      ▼             ▼              ▼              │
│  ┌─────────┐  ┌─────────┐   ┌─────────┐         │
│  │HTTPRoute│  │HTTPRoute│   │HTTPRoute│         │
│  │Team A   │  │Team B   │   │Team C   │         │
│  │namespace│  │namespace│   │namespace│         │
│  │team-a   │  │team-b   │   │team-c   │         │
│  └────┬────┘  └────┬────┘   └────┬────┘         │
│       │            │             │               │
│       ▼            ▼             ▼               │
│   Service      Service       Service            │
│   (team-a)     (team-b)      (team-c)           │
│       │            │             │               │
│       ▼            ▼             ▼               │
│    App-1        App-2         App-3             │
└──────────────────────────────────────────────────┘

Cost: 1 × $20/month = $20/month
Routing: Host + Path + Headers + Weights + More
TLS: Advanced, with delegation
Management: Role-separated, multi-tenant
Features: Native, portable, extensible
```

### 7.4 Component Responsibility Matrix

| Component | Who Manages | Responsibilities | Ingress | Gateway API |
|-----------|-------------|------------------|---------|-------------|
| **Infrastructure** | Platform/Infra Team | Cloud LB, networking, certificates | Manual | GatewayClass |
| **Gateway/Proxy** | Cluster Operators | Listeners, policies, security | Implicit | Gateway |
| **Routing Rules** | App Developers | Hostnames, paths, backends | Ingress | HTTPRoute |
| **TLS Certificates** | Security Team | Certificate lifecycle | Mixed | Gateway |
| **Backend Services** | App Developers | Service definition | Service | Service |

### 7.5 Traffic Flow Comparison

**Ingress Flow:**

```
1. Client → DNS → app.example.com → 52.1.2.3
2. 52.1.2.3 → AWS NLB → NodePort
3. NodePort → NGINX Ingress Controller Pod
4. NGINX reads Host header: app.example.com
5. NGINX looks up Ingress resource for app.example.com
6. NGINX proxies to Service ClusterIP
7. Service load balances to Pod
8. Pod processes request
```

**Gateway API Flow:**

```
1. Client → DNS → app.example.com → 52.1.2.3
2. 52.1.2.3 → AWS NLB → NodePort
3. NodePort → Gateway implementation Pod (Envoy/NGINX/etc)
4. Gateway reads Host header: app.example.com
5. Gateway looks up HTTPRoute for app.example.com
6. HTTPRoute attached to Gateway
7. Gateway evaluates routing rules (path, headers, etc)
8. Gateway proxies to Service (possibly with weights)
9. Service load balances to Pod
10. Pod processes request
```

**Key Difference:**

Gateway API has **richer routing evaluation** with more criteria and control.

---

## 8. Gateway API Implementations

### 8.1 What Does "Implementation" Mean?

An implementation is software that:
1. Installs the Gateway API CRDs
2. Runs controllers that watch Gateway API resources
3. Provisions and configures underlying proxy/load balancer
4. Implements the Gateway API specification

**Important:** Implementation ≠ Proxy

Example:
- **Envoy Gateway** = Controller + Envoy Proxy
- **NGINX Gateway Fabric** = Controller + NGINX Proxy
- **Istio** = Control plane + Envoy Proxy

### 8.2 Popular Implementations

#### 1. **Envoy Gateway**

**What it is:**
- Official Gateway API implementation from Envoy community
- Uses Envoy proxy under the hood
- Purpose-built for Gateway API

**Architecture:**
```
Gateway API Resources
        ↓
Envoy Gateway Controller
        ↓
Envoy Proxy (xDS API)
        ↓
Backend Services
```

**Pros:**
- ✅ Native Gateway API support
- ✅ Feature-rich (Envoy's capabilities)
- ✅ Active development
- ✅ CNCF project
- ✅ Excellent observability

**Cons:**
- ❌ Relatively new
- ❌ Learning curve for Envoy
- ❌ More resource usage

**Best for:**
- New deployments
- Cloud-native architectures
- Teams comfortable with Envoy
- Need advanced features

#### 2. **Istio**

**What it is:**
- Service mesh with Gateway API support
- Uses Envoy proxy
- Comprehensive traffic management

**Architecture:**
```
Gateway API Resources
        ↓
Istio Control Plane (istiod)
        ↓
Envoy Proxy (sidecar + gateway)
        ↓
Backend Services
```

**Pros:**
- ✅ Full service mesh capabilities
- ✅ Advanced traffic management
- ✅ Strong security features (mTLS)
- ✅ Excellent observability
- ✅ Multi-cluster support

**Cons:**
- ❌ Complex to operate
- ❌ Higher resource usage
- ❌ Steep learning curve
- ❌ Might be overkill for simple use cases

**Best for:**
- Microservices architectures
- Need service mesh features
- Security-focused environments
- Multi-cluster scenarios

#### 3. **Cilium**

**What it is:**
- eBPF-based networking and security
- Gateway API support in Cilium
- High performance

**Architecture:**
```
Gateway API Resources
        ↓
Cilium Operator
        ↓
eBPF programs in kernel
        ↓
Backend Services
```

**Pros:**
- ✅ eBPF performance benefits
- ✅ Integrated with Cilium CNI
- ✅ Advanced network policies
- ✅ Excellent observability

**Cons:**
- ❌ Requires Cilium as CNI
- ❌ Linux kernel version requirements
- ❌ Less mature Gateway API support

**Best for:**
- Already using Cilium
- Need high performance
- Want integrated networking + Gateway

#### 4. **NGINX Gateway Fabric**

**What it is:**
- Official NGINX implementation of Gateway API
- Uses NGINX as proxy
- From the NGINX Ingress Controller team

**Architecture:**
```
Gateway API Resources
        ↓
NGINX Gateway Controller
        ↓
NGINX Proxy
        ↓
Backend Services
```

**Pros:**
- ✅ NGINX's proven stability
- ✅ Familiar to NGINX users
- ✅ Good performance
- ✅ Clear migration path from NGINX Ingress

**Cons:**
- ❌ Feature set still growing
- ❌ Not as advanced as Envoy-based options

**Best for:**
- Teams familiar with NGINX
- Migrating from NGINX Ingress Controller
- Need stable, proven technology

#### 5. **Traefik**

**What it is:**
- Modern reverse proxy and load balancer
- Native Kubernetes support
- Gateway API support

**Pros:**
- ✅ Easy to configure
- ✅ Automatic Let's Encrypt
- ✅ Nice dashboard
- ✅ Good documentation

**Cons:**
- ❌ Gateway API support still maturing

**Best for:**
- Smaller deployments
- Need simplicity
- Want automatic TLS

#### 6. **Kong**

**What it is:**
- API Gateway with Gateway API support
- Rich plugin ecosystem
- Enterprise features

**Pros:**
- ✅ Extensive plugin system
- ✅ API management features
- ✅ Enterprise support available

**Cons:**
- ❌ More complex
- ❌ Some features require enterprise

**Best for:**
- API-first architectures
- Need API management
- Existing Kong users

#### 7. **AWS Gateway API Controller**

**What it is:**
- AWS's implementation
- Provisions AWS ALB/NLB
- Native AWS integration

**Architecture:**
```
Gateway API Resources
        ↓
AWS Gateway Controller
        ↓
AWS ALB/NLB (via AWS API)
        ↓
Backend Services (Target Groups)
```

**Pros:**
- ✅ Native AWS integration
- ✅ Uses AWS load balancers
- ✅ Familiar for AWS users
- ✅ Smooth migration from ALB Ingress Controller
- ✅ No in-cluster proxy needed
- ✅ AWS support

**Cons:**
- ❌ AWS-specific (not portable)
- ❌ Limited to AWS capabilities
- ❌ Gateway API support is newer

**Best for:**
- **EKS clusters (like yours!)**
- Teams already using AWS
- Want to leverage AWS load balancers
- Migrating from ALB Ingress Controller

#### 8. **Google Cloud GKE Gateway**

**What it is:**
- Google Cloud's Gateway API implementation
- Provisions Google Cloud Load Balancer

**Best for:**
- GKE clusters

#### 9. **Azure Application Gateway for Containers**

**What it is:**
- Microsoft Azure's implementation
- Uses Azure Application Gateway

**Best for:**
- AKS clusters

### 8.3 Implementation Comparison Matrix

| Implementation | Proxy | Cloud Native | Complexity | Maturity | Best For |
|----------------|-------|--------------|------------|----------|----------|
| **Envoy Gateway** | Envoy | ✅ | Medium | Medium | New deployments |
| **Istio** | Envoy | ✅ | High | High | Service mesh needs |
| **Cilium** | eBPF | ✅ | Medium | Medium | Cilium users |
| **NGINX Gateway** | NGINX | ✅ | Low | Medium | NGINX users |
| **Traefik** | Traefik | ✅ | Low | Medium | Simplicity |
| **Kong** | Kong | ✅ | Medium | High | API Management |
| **AWS Gateway Controller** | AWS ALB/NLB | AWS | Low | Medium | **EKS (Recommended for you)** |
| **GKE Gateway** | GCP GLB | GCP | Low | High | GKE |
| **Azure AGFC** | Azure AppGW | Azure | Low | Medium | AKS |

### 8.4 Conformance Levels

Gateway API defines conformance levels:

**Core (Required):**
- GatewayClass
- Gateway
- HTTPRoute
- Basic routing features

**Extended (Optional):**
- Advanced routing (header, query param)
- Request/response modification
- Traffic splitting
- Redirect, rewrite

**Implementation-Specific:**
- Custom features
- Vendor extensions
- Cloud-specific integrations

**Check conformance reports:**
https://gateway-api.sigs.k8s.io/implementations/

### 8.5 Recommendation for Your EKS Environment

**Primary Recommendation: AWS Gateway API Controller**

**Why:**

1. **Smooth Migration Path:**
   - You're currently using ALB Ingress Controller
   - AWS Gateway API Controller is the natural evolution
   - Similar architecture and concepts
   - AWS support and documentation

2. **AWS Integration:**
   - Provisions AWS ALB or NLB
   - Uses AWS Target Groups
   - Integrates with AWS Certificate Manager
   - Leverages Route 53 for DNS

3. **Cost-Effective:**
   - No in-cluster proxy pods needed
   - Uses existing AWS infrastructure
   - Familiar AWS billing

4. **Operational Simplicity:**
   - Leverages AWS managed services
   - Less infrastructure to manage
   - AWS support available

**Alternative: Envoy Gateway**

**If you need:**
- More advanced routing features
- Want to avoid AWS lock-in
- Need features not in AWS Gateway API Controller
- Plan to go multi-cloud

**We'll use AWS Gateway API Controller** as the primary implementation in this learning program, with notes on Envoy Gateway for comparison.

---

## 🎯 Key Takeaways

1. **Services (ClusterIP, NodePort, LoadBalancer) are for simple connectivity**
   - LoadBalancer = one LB per service = expensive

2. **Ingress solved the "one LB for many services" problem**
   - But has limitations: annotations, limited features, no role separation

3. **Gateway API is the next-generation solution**
   - Role-oriented, expressive, portable, extensible
   - NOT a replacement for all Ingress immediately
   - Both can coexist

4. **Gateway API is NOT a single product**
   - It's an API specification (CRDs)
   - Multiple implementations exist
   - Choose based on your needs

5. **For EKS: AWS Gateway API Controller is recommended**
   - Smooth migration from ALB Ingress Controller
   - Native AWS integration
   - Cost-effective and operationally simple

---

## 📝 Lab Exercises

### Lab 1.1: Deploy All Service Types

Create a simple application and expose it using all three service types to understand the differences.

**See:** `labs/lab-1.1-service-types.md`

### Lab 1.2: Deploy NGINX Ingress Controller

Install NGINX Ingress Controller and create basic Ingress resources.

**See:** `labs/lab-1.2-nginx-ingress.md`

### Lab 1.3: Explore NGINX Configuration

Examine the generated nginx.conf and understand how Ingress translates to NGINX config.

**See:** `labs/lab-1.3-nginx-internals.md`

### Lab 1.4: Annotation Comparison

Create the same routing using different Ingress controllers and compare annotations.

**See:** `labs/lab-1.4-annotation-hell.md`

---

## 🔍 Verification Questions

Test your understanding:

1. What is the difference between ClusterIP, NodePort, and LoadBalancer services?
2. Why was Ingress introduced?
3. What does an Ingress Controller do vs. an Ingress resource?
4. What are the main limitations of the Ingress API?
5. Why are annotations problematic?
6. What problems does Gateway API solve?
7. Is Gateway API a proxy or load balancer?
8. Is Ingress deprecated?
9. What are the three main Gateway API resources?
10. Which implementation is recommended for EKS and why?

---

## 📚 Additional Resources

- [Kubernetes Networking Concepts](https://kubernetes.io/docs/concepts/services-networking/)
- [Ingress Documentation](https://kubernetes.io/docs/concepts/services-networking/ingress/)
- [Gateway API Official Site](https://gateway-api.sigs.k8s.io/)
- [Gateway API GAMMA Initiative (Service Mesh)](https://gateway-api.sigs.k8s.io/mesh/)
- [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/)

---

**Next Module:** [Module 02: Gateway API Architecture and Core Concepts](../module-02-architecture-concepts/README.md)
