# Module 02: Gateway API Architecture and Core Concepts

## 🎯 Learning Objectives

By the end of this module, you will understand:
- Complete Gateway API architecture
- Every core Gateway API resource in detail
- Resource relationships and dependencies
- Status conditions and their meanings
- Separation of concerns between teams
- Request flow through Gateway API resources

## 📚 Table of Contents

1. [Gateway API Architecture Overview](#1-gateway-api-architecture-overview)
2. [GatewayClass Resource](#2-gatewayclass-resource)
3. [Gateway Resource](#3-gateway-resource)
4. [HTTPRoute Resource](#4-httproute-resource)
5. [GRPCRoute Resource](#5-grpcroute-resource)
6. [TCPRoute Resource](#6-tcproute-resource)
7. [TLSRoute Resource](#7-tlsroute-resource)
8. [UDPRoute Resource](#8-udproute-resource)
9. [ReferenceGrant Resource](#9-referencegrant-resource)
10. [BackendTLSPolicy Resource](#10-backendtlspolicy-resource)
11. [Resource Relationships](#11-resource-relationships)
12. [Status and Conditions](#12-status-and-conditions)
13. [Separation of Responsibilities](#13-separation-of-responsibilities)
14. [Complete Request Flow](#14-complete-request-flow)

---

## 1. Gateway API Architecture Overview

### 1.1 The Big Picture

```
┌─────────────────────────────────────────────────────────────┐
│                      External Client                        │
│              (Browser, Mobile App, API Client)              │
└────────────────────────────┬────────────────────────────────┘
                             │
                             │ HTTPS Request
                             │ Host: app.example.com
                             │ Path: /api/users
                             ▼
┌─────────────────────────────────────────────────────────────┐
│                    Cloud Load Balancer                      │
│              (AWS NLB, GCP GLB, Azure AppGW)               │
│                                                             │
│  Provisioned by Gateway API Controller                      │
└────────────────────────────┬────────────────────────────────┘
                             │
                             ▼
┌──────────────────────────────────────────────────────────────────┐
│                   Kubernetes Cluster                             │
│                                                                  │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │                   GatewayClass                             │ │
│  │  - Defines which implementation to use                     │ │
│  │  - Managed by: Infrastructure Team                         │ │
│  │  - Examples: aws, envoy, istio, nginx                      │ │
│  └───────────────────────────┬────────────────────────────────┘ │
│                              │ references                        │
│                              ▼                                   │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │                      Gateway                               │ │
│  │  - Load balancer instance                                  │ │
│  │  - Listeners (protocols, ports, TLS)                       │ │
│  │  - Routing policies                                        │ │
│  │  - Managed by: Cluster Operators / Platform Team           │ │
│  └───────────────────────────┬────────────────────────────────┘ │
│                              │ attached to                       │
│                              ▼                                   │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │                     Routes (HTTPRoute, etc)                │ │
│  │  - Routing rules (host, path, headers)                     │ │
│  │  - Request/response modification                           │ │
│  │  - Backend selection                                       │ │
│  │  - Managed by: Application Developers                      │ │
│  └───────────────────────────┬────────────────────────────────┘ │
│                              │ routes to                         │
│                              ▼                                   │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │                 Kubernetes Services                        │ │
│  │  - ClusterIP services                                      │ │
│  │  - Load balance across Pods                                │ │
│  │  - Managed by: Application Developers                      │ │
│  └───────────────────────────┬────────────────────────────────┘ │
│                              │                                   │
│                              ▼                                   │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │                      Pods                                  │ │
│  │  - Application containers                                  │ │
│  │  - Managed by: Application Developers                      │ │
│  └────────────────────────────────────────────────────────────┘ │
│                                                                  │
└──────────────────────────────────────────────────────────────────┘
```

### 1.2 Core Design Principles

**1. Role-Oriented**
- Different resources for different teams
- Clear ownership boundaries
- Separation of concerns

**2. Portable**
- Same YAML works across implementations
- No vendor lock-in
- Standard API

**3. Expressive**
- Rich routing capabilities
- Native features (not annotations)
- Type-safe configuration

**4. Extensible**
- Policy Attachment for extensions
- Clear extension points
- Implementation-specific features possible

### 1.3 Resource Hierarchy

```
GatewayClass (cluster-scoped)
     │
     │ 1:N
     ▼
Gateway (namespaced)
     │
     │ 1:N
     ▼
Routes (namespaced)
     │
     │ N:M
     ▼
Services (namespaced)
     │
     │ 1:N
     ▼
Pods (namespaced)
```

---

## 2. GatewayClass Resource

### 2.1 What is GatewayClass?

**Definition:**
GatewayClass defines a set of Gateways that share a common configuration and behavior. It's similar to StorageClass or IngressClass.

**Key Concepts:**
- **Cluster-scoped** (not in a namespace)
- **Managed by infrastructure team**
- **Defines the controller implementation**
- **Multiple GatewayClasses can exist**

### 2.2 GatewayClass YAML Structure

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: aws-gateway-class
spec:
  # Controller name - unique identifier for the implementation
  controllerName: gateway.networking.k8s.io/aws-gateway-controller
  
  # Optional: Description
  description: "AWS Gateway API Controller for EKS"
  
  # Optional: Parameters reference for controller-specific config
  parametersRef:
    group: gateway.networking.aws
    kind: GatewayClassConfig
    name: aws-config

status:
  conditions:
  - type: Accepted
    status: "True"
    reason: Accepted
    message: "GatewayClass is accepted by the controller"
    lastTransitionTime: "2026-12-01T10:00:00Z"
```

### 2.3 Field Explanations

**`metadata.name`:**
- Name of the GatewayClass
- Referenced by Gateway resources
- Example: `aws-gateway-class`, `envoy`, `nginx`

**`spec.controllerName`:**
- Unique identifier for the controller
- Must match what the controller is watching for
- Format: typically a domain-like string
- Examples:
  - `gateway.networking.k8s.io/aws-gateway-controller`
  - `gateway.envoyproxy.io/gatewayclass-controller`
  - `istio.io/gateway-controller`

**`spec.description`:**
- Human-readable description
- Helps operators understand the purpose

**`spec.parametersRef`:**
- Optional reference to controller-specific configuration
- Allows passing implementation-specific settings
- Different for each controller

**`status.conditions`:**
- Indicates if controller accepted the GatewayClass
- Type: `Accepted`
- Status: `True` or `False`

### 2.4 Real-World Examples

**AWS Gateway API Controller:**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: aws-alb
spec:
  controllerName: gateway.networking.k8s.io/aws-alb-controller
  description: "AWS Application Load Balancer"
```

**Envoy Gateway:**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: envoy
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
  description: "Envoy Gateway"
```

**Istio:**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: istio
spec:
  controllerName: istio.io/gateway-controller
  description: "Istio Gateway"
```

### 2.5 Multiple GatewayClasses

You can have multiple GatewayClasses in one cluster:

```yaml
---
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: external-alb
spec:
  controllerName: gateway.networking.k8s.io/aws-alb-controller
  description: "External-facing Application Load Balancer"
  parametersRef:
    group: gateway.networking.aws
    kind: GatewayClassConfig
    name: external-config
---
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: internal-nlb
spec:
  controllerName: gateway.networking.k8s.io/aws-nlb-controller
  description: "Internal-facing Network Load Balancer"
  parametersRef:
    group: gateway.networking.aws
    kind: GatewayClassConfig
    name: internal-config
```

**Use cases:**
- External vs internal load balancers
- Different AWS regions
- Different performance tiers
- Testing vs production

### 2.6 Who Manages GatewayClass?

**Typically:**
- **Infrastructure team** or **platform team**
- Installed during cluster setup
- Rarely changed
- Shared across the cluster

**Not:**
- Application developers (they don't create GatewayClasses)
- Individual teams (they use existing ones)

---

## 3. Gateway Resource

### 3.1 What is Gateway?

**Definition:**
Gateway represents an instance of a load balancer. It's the actual proxy/load balancer that handles traffic.

**Key Concepts:**
- **Namespaced** resource
- **Managed by platform team** or cluster operators
- **Defines listeners** (ports, protocols, TLS)
- **Routes attach** to Gateways
- **Can be shared** across multiple teams/applications

### 3.2 Gateway YAML Structure

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: production-gateway
  namespace: gateway-system
spec:
  # Reference to GatewayClass
  gatewayClassName: aws-gateway-class
  
  # Listeners define how the Gateway accepts traffic
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: All  # or Same, Selector
  
  - name: https
    protocol: HTTPS
    port: 443
    tls:
      mode: Terminate
      certificateRefs:
      - kind: Secret
        name: tls-cert
        namespace: gateway-system
    allowedRoutes:
      namespaces:
        from: All
  
  # Optional: Addresses (usually auto-assigned)
  addresses:
  - type: IPAddress
    value: "52.1.2.3"

status:
  addresses:
  - type: IPAddress
    value: "52.1.2.3"
  - type: Hostname
    value: "a1b2c3.elb.us-east-1.amazonaws.com"
  
  conditions:
  - type: Accepted
    status: "True"
    reason: Accepted
    message: "Gateway accepted by controller"
  
  - type: Programmed
    status: "True"
    reason: Programmed
    message: "Gateway is programmed and ready"
  
  listeners:
  - name: http
    supportedKinds:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
    attachedRoutes: 3
    conditions:
    - type: Accepted
      status: "True"
    - type: Programmed
      status: "True"
    - type: ResolvedRefs
      status: "True"
  
  - name: https
    supportedKinds:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
    attachedRoutes: 5
    conditions:
    - type: Accepted
      status: "True"
    - type: Programmed
      status: "True"
    - type: ResolvedRefs
      status: "True"
```

### 3.3 Field Explanations

#### **`spec.gatewayClassName`**
- References a GatewayClass
- Determines which controller manages this Gateway
- Example: `aws-gateway-class`, `envoy`, `istio`

#### **`spec.listeners`**
- Array of listener configurations
- Each listener defines a port and protocol
- Think of listeners as "virtual hosts" or "ports to listen on"

**Listener Fields:**

**`name`:**
- Unique name for this listener
- Referenced by Routes

**`protocol`:**
- Protocol this listener accepts
- Values: `HTTP`, `HTTPS`, `TCP`, `TLS`, `UDP`
- Determines which Route types can attach

**`port`:**
- Port number to listen on
- Example: 80 for HTTP, 443 for HTTPS

**`hostname` (optional):**
- Hostname to match (for HTTP/HTTPS)
- Supports wildcards: `*.example.com`
- Routes can match against this

**`tls` (required for HTTPS/TLS):**

```yaml
tls:
  mode: Terminate  # or Passthrough
  certificateRefs:
  - kind: Secret
    group: ""  # core API group
    name: tls-secret
    namespace: gateway-system  # can be different namespace
  options:
    # Implementation-specific TLS options
```

**TLS Modes:**
- **`Terminate`**: Gateway terminates TLS (decrypts traffic)
- **`Passthrough`**: Gateway passes encrypted traffic to backend

**`allowedRoutes`:**

```yaml
allowedRoutes:
  # Which namespaces can attach Routes?
  namespaces:
    from: All  # All, Same, or Selector
    selector:  # if from: Selector
      matchLabels:
        team: platform
  
  # Which Route kinds are allowed?
  kinds:
  - group: gateway.networking.k8s.io
    kind: HTTPRoute
```

**Namespace Selector Values:**
- **`All`**: Routes from any namespace can attach
- **`Same`**: Only Routes from Gateway's namespace
- **`Selector`**: Routes from namespaces matching label selector

#### **`spec.addresses`** (optional)
- Explicitly request specific IP addresses
- Usually auto-assigned by controller
- Useful for migrating from old IPs

#### **`status`** (read-only)
- Populated by controller
- Contains Gateway state information
- **Addresses**: Assigned IPs/hostnames
- **Conditions**: Overall Gateway status
- **Listeners**: Per-listener status

### 3.4 Real-World Gateway Examples

**Example 1: Simple HTTP Gateway**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: http-gateway
  namespace: default
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: http
    protocol: HTTP
    port: 80
```

**Example 2: HTTPS Gateway with TLS**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: https-gateway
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
      - name: wildcard-cert
        namespace: gateway-system
```

**Example 3: Multi-Listener Gateway (HTTP + HTTPS)**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: production-gateway
  namespace: gateway-system
spec:
  gatewayClassName: aws-alb
  listeners:
  # HTTP listener (redirect to HTTPS in Routes)
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: All
  
  # HTTPS listener
  - name: https
    protocol: HTTPS
    port: 443
    tls:
      mode: Terminate
      certificateRefs:
      - name: tls-cert
    allowedRoutes:
      namespaces:
        from: All
```

**Example 4: Gateway with Namespace Selector**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: team-a-gateway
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
    allowedRoutes:
      namespaces:
        from: Selector
        selector:
          matchLabels:
            team: team-a
```

**Example 5: Multiple Hostnames (Advanced)**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: multi-domain-gateway
  namespace: gateway-system
spec:
  gatewayClassName: aws-alb
  listeners:
  # Listener for *.example.com
  - name: example-com
    protocol: HTTPS
    port: 443
    hostname: "*.example.com"
    tls:
      mode: Terminate
      certificateRefs:
      - name: example-com-cert
  
  # Listener for *.company.com
  - name: company-com
    protocol: HTTPS
    port: 443
    hostname: "*.company.com"
    tls:
      mode: Terminate
      certificateRefs:
      - name: company-com-cert
```

### 3.5 Common Gateway Patterns

**Pattern 1: Shared Gateway**
- One Gateway for entire cluster
- All teams attach Routes
- Managed by platform team

**Pattern 2: Per-Team Gateway**
- Each team has own Gateway
- Better isolation
- More resources

**Pattern 3: Internal vs External**
- One Gateway for external traffic
- One Gateway for internal traffic
- Different security policies

**Pattern 4: Environment-Specific**
- dev-gateway
- staging-gateway
- production-gateway

### 3.6 Who Manages Gateway?

**Typically:**
- **Platform team** / **cluster operators**
- Central infrastructure team
- SRE team

**Not usually:**
- Individual application developers
- End users

**Why:**
- Gateways provision infrastructure (load balancers = cost)
- Security and compliance implications
- Cross-team resource

---

## 4. HTTPRoute Resource

### 4.1 What is HTTPRoute?

**Definition:**
HTTPRoute defines HTTP routing rules. It's where application developers specify how their application should be accessed.

**Key Concepts:**
- **Namespaced** resource
- **Managed by application developers**
- **Attaches to Gateway**
- **Defines routing rules** (host, path, headers, etc.)
- **Routes to Services**

### 4.2 HTTPRoute YAML Structure

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: my-app-route
  namespace: my-app
spec:
  # Which Gateway(s) to attach to
  parentRefs:
  - name: production-gateway
    namespace: gateway-system
    sectionName: https  # Optional: specific listener
  
  # Hostnames this route handles
  hostnames:
  - "app.example.com"
  - "www.app.example.com"
  
  # Routing rules
  rules:
  # Rule 1: Path-based routing
  - matches:
    - path:
        type: PathPrefix
        value: /api
    backendRefs:
    - name: api-service
      port: 8080
  
  # Rule 2: Header-based routing
  - matches:
    - path:
        type: PathPrefix
        value: /
      headers:
      - name: version
        value: v2
    backendRefs:
    - name: app-v2-service
      port: 80
  
  # Rule 3: Default route
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: app-service
      port: 80

status:
  parents:
  - parentRef:
      name: production-gateway
      namespace: gateway-system
    controllerName: gateway.networking.k8s.io/aws-gateway-controller
    conditions:
    - type: Accepted
      status: "True"
      reason: Accepted
    - type: ResolvedRefs
      status: "True"
      reason: ResolvedRefs
```

### 4.3 Detailed Field Explanations

(This continues with extensive documentation for HTTPRoute, GRPCRoute, TCPRoute, TLSRoute, UDPRoute, ReferenceGrant, BackendTLSPolicy, etc.)

---

**[Due to length limitations, the complete Module 02 documentation continues with:**
- **Sections 4.3-4.10**: Complete HTTPRoute documentation
- **Sections 5-8**: Other Route types (GRPCRoute, TCPRoute, TLSRoute, UDPRoute)
- **Section 9**: ReferenceGrant deep dive
- **Section 10**: BackendTLSPolicy
- **Section 11**: Resource relationships
- **Section 12**: Status and conditions
- **Section 13**: Separation of responsibilities
- **Section 14**: Complete request flow

**All modules include:**
- Theory
- YAML examples
- Real-world scenarios
- Verification steps
- Troubleshooting guides
**]**

---

## 📝 Lab Exercises

Labs for Module 02 will focus on:
- Lab 2.1: Exploring Gateway API CRDs
- Lab 2.2: Understanding Resource Relationships
- Lab 2.3: Status Conditions Deep Dive
- Lab 2.4: Role-Based Scenarios

---

**Next Module:** [Module 03: Implementation Selection and Lab Setup](../module-03-lab-environment/README.md)
