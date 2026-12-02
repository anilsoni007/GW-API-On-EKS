# Module 04: First End-to-End Gateway API Implementation

## 🎯 Learning Objectives

By the end of this module, you will:
- Deploy your first complete Gateway API stack
- Understand every field in GatewayClass, Gateway, and HTTPRoute YAML
- Verify Gateway and HTTPRoute status conditions
- Trace complete request flow from client to Pod
- Troubleshoot common connectivity issues
- Understand how AWS provisions load balancers

## 📚 Prerequisites

- Completed Module 01-03
- AWS Gateway API Controller installed
- kubectl configured for your EKS cluster
- Basic understanding of Kubernetes Services

## 📋 Table of Contents

1. [Architecture Overview](#1-architecture-overview)
2. [Deploy Sample Application](#2-deploy-sample-application)
3. [Create GatewayClass](#3-create-gatewayclass)
4. [Create Gateway](#4-create-gateway)
5. [Create HTTPRoute](#5-create-httproute)
6. [Verify and Test](#6-verify-and-test)
7. [Complete Request Flow](#7-complete-request-flow)
8. [Troubleshooting](#8-troubleshooting)

---

## 1. Architecture Overview

### What We'll Build

```
Internet
   │
   ▼
AWS Application Load Balancer (ALB)
   │  (Created by AWS Gateway API Controller)
   │
   ▼
┌─────────────────────────────────────────────┐
│          EKS Cluster                        │
│                                             │
│  ┌────────────────────────────────────┐    │
│  │      GatewayClass: aws-alb         │    │
│  │  (Controller definition)           │    │
│  └────────────┬───────────────────────┘    │
│               │                             │
│               ▼                             │
│  ┌────────────────────────────────────┐    │
│  │      Gateway: demo-gateway         │    │
│  │  Listener: HTTP port 80            │    │
│  │  Status: Programmed                │    │
│  └────────────┬───────────────────────┘    │
│               │                             │
│               ▼                             │
│  ┌────────────────────────────────────┐    │
│  │   HTTPRoute: demo-route            │    │
│  │   Host: demo.example.com           │    │
│  │   Path: /                          │    │
│  └────────────┬───────────────────────┘    │
│               │                             │
│               ▼                             │
│  ┌────────────────────────────────────┐    │
│  │   Service: demo-service            │    │
│  │   Type: ClusterIP                  │    │
│  │   Port: 80 → 8080                  │    │
│  └────────────┬───────────────────────┘    │
│               │                             │
│               ▼                             │
│  ┌─────────────────────────────────┐       │
│  │  Pods: demo-app                 │       │
│  │  Replicas: 3                    │       │
│  │  Container Port: 8080           │       │
│  └─────────────────────────────────┘       │
└─────────────────────────────────────────────┘
```

### Component Responsibilities

| Component | Managed By | Purpose |
|-----------|------------|---------|
| **GatewayClass** | Infrastructure Team | Define controller implementation |
| **Gateway** | Platform Team | Load balancer instance, listeners |
| **HTTPRoute** | App Developers | Routing rules, backends |
| **Service** | App Developers | Pod load balancing |
| **Deployment** | App Developers | Application pods |

---

## 2. Deploy Sample Application

### 2.1 Create Namespace

```bash
# Create a namespace for our demo
kubectl create namespace demo

# Set as default for convenience
kubectl config set-context --current --namespace=demo
```

### 2.2 Deploy Application

**File: `manifests/01-deployment.yaml`**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: demo-app
  namespace: demo
  labels:
    app: demo-app
spec:
  replicas: 3
  selector:
    matchLabels:
      app: demo-app
  template:
    metadata:
      labels:
        app: demo-app
    spec:
      containers:
      - name: nginx
        image: nginxdemos/hello:latest
        ports:
        - containerPort: 8080
          name: http
        resources:
          requests:
            memory: "64Mi"
            cpu: "100m"
          limits:
            memory: "128Mi"
            cpu: "200m"
        livenessProbe:
          httpGet:
            path: /
            port: 8080
          initialDelaySeconds: 5
          periodSeconds: 10
        readinessProbe:
          httpGet:
            path: /
            port: 8080
          initialDelaySeconds: 3
          periodSeconds: 5
```

**Apply:**

```bash
kubectl apply -f manifests/01-deployment.yaml

# Verify pods are running
kubectl get pods -n demo
kubectl get pods -n demo -o wide

# Check pod logs
kubectl logs -n demo -l app=demo-app --tail=10
```

**Expected Output:**

```
NAME                        READY   STATUS    RESTARTS   AGE
demo-app-7d9f8c8b6f-abc12   1/1     Running   0          30s
demo-app-7d9f8c8b6f-def34   1/1     Running   0          30s
demo-app-7d9f8c8b6f-ghi56   1/1     Running   0          30s
```

### 2.3 Create Service

**File: `manifests/02-service.yaml`**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: demo-service
  namespace: demo
  labels:
    app: demo-app
spec:
  type: ClusterIP
  selector:
    app: demo-app
  ports:
  - name: http
    protocol: TCP
    port: 80          # Service port
    targetPort: 8080  # Container port
```

**Field Explanations:**

- **`type: ClusterIP`**: Internal cluster IP (not externally accessible)
- **`selector`**: Matches pods with label `app: demo-app`
- **`port: 80`**: Port exposed by the Service
- **`targetPort: 8080`**: Port on the Pod container

**Apply:**

```bash
kubectl apply -f manifests/02-service.yaml

# Verify service
kubectl get svc -n demo demo-service

# Check endpoints (should show 3 pod IPs)
kubectl get endpoints -n demo demo-service

# Describe service
kubectl describe svc -n demo demo-service
```

**Expected Output:**

```
NAME           TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)   AGE
demo-service   ClusterIP   10.100.123.45   <none>        80/TCP    10s

Endpoints: 10.244.1.5:8080,10.244.2.7:8080,10.244.3.9:8080
```

**Test Service (from within cluster):**

```bash
# Create a test pod
kubectl run test --rm -it --image=curlimages/curl -n demo -- sh

# Inside the pod:
curl http://demo-service

# You should see the nginx-demos/hello response
# Exit: exit
```

---

## 3. Create GatewayClass

### 3.1 GatewayClass YAML

**File: `manifests/03-gatewayclass.yaml`**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: aws-alb
spec:
  controllerName: gateway.networking.k8s.io/aws-alb-controller
  description: "AWS Application Load Balancer"
```

### 3.2 Field-by-Field Explanation

**`apiVersion: gateway.networking.k8s.io/v1`**
- Gateway API group and version
- `v1` = stable API

**`kind: GatewayClass`**
- Resource type
- Cluster-scoped (no namespace)

**`metadata.name: aws-alb`**
- Name of this GatewayClass
- Gateways reference this name

**`spec.controllerName`**
- Unique identifier for the controller
- Must match what AWS Load Balancer Controller watches
- Format: domain-style string
- **Critical**: Must be exactly `gateway.networking.k8s.io/aws-alb-controller`

**`spec.description`**
- Human-readable description
- Helps operators understand purpose

### 3.3 Apply and Verify

```bash
# Apply GatewayClass
kubectl apply -f manifests/03-gatewayclass.yaml

# Verify
kubectl get gatewayclass

# Detailed view
kubectl describe gatewayclass aws-alb
```

**Expected Output:**

```
NAME      CONTROLLER                                       ACCEPTED   AGE
aws-alb   gateway.networking.k8s.io/aws-alb-controller     True       10s
```

**Check Status:**

```bash
kubectl get gatewayclass aws-alb -o yaml
```

**Look for:**

```yaml
status:
  conditions:
  - type: Accepted
    status: "True"
    reason: Accepted
    message: "GatewayClass accepted by controller"
    lastTransitionTime: "2026-12-01T10:00:00Z"
```

**If NOT Accepted:**
- Check controller is running: `kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller`
- Check controller logs: `kubectl logs -n kube-system deployment/aws-load-balancer-controller`
- Verify controllerName matches

---

## 4. Create Gateway

### 4.1 Gateway YAML

**File: `manifests/04-gateway.yaml`**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: demo-gateway
  namespace: demo
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: Same
```

### 4.2 Field-by-Field Explanation

**`apiVersion: gateway.networking.k8s.io/v1`**
- Gateway API v1 (stable)

**`kind: Gateway`**
- Resource type
- Namespaced (belongs to a namespace)

**`metadata.name: demo-gateway`**
- Name of this Gateway
- HTTPRoutes will reference this

**`metadata.namespace: demo`**
- Gateway belongs to `demo` namespace
- Can be referenced by routes in same or other namespaces (depends on allowedRoutes)

**`spec.gatewayClassName: aws-alb`**
- References the GatewayClass we created
- Tells AWS controller to manage this Gateway
- Must match an existing GatewayClass

**`spec.listeners`**
- Array of listener configurations
- Each listener defines a port/protocol to accept traffic

**Listener Fields:**

**`name: http`**
- Unique name for this listener within Gateway
- HTTPRoutes can target specific listeners

**`protocol: HTTP`**
- Protocol this listener accepts
- Options: `HTTP`, `HTTPS`, `TCP`, `TLS`, `UDP`
- Determines which Route types can attach

**`port: 80`**
- Port number to listen on
- Standard HTTP port

**`allowedRoutes`**
- Controls which Routes can attach to this listener

**`allowedRoutes.namespaces.from`**
- Options:
  - **`Same`**: Only routes in same namespace as Gateway
  - **`All`**: Routes from any namespace
  - **`Selector`**: Routes from namespaces matching label selector

### 4.3 Apply and Verify

```bash
# Apply Gateway
kubectl apply -f manifests/04-gateway.yaml

# Watch Gateway status (takes 1-2 minutes for AWS to provision ALB)
kubectl get gateway -n demo demo-gateway -w

# Press Ctrl+C when status shows Programmed

# Detailed view
kubectl describe gateway -n demo demo-gateway
```

**Expected Output (after ~2 minutes):**

```
NAME           CLASS     ADDRESS                                           PROGRAMMED   AGE
demo-gateway   aws-alb   k8s-demo-demogat-abc123-1234567890.us-east-1...  True         2m
```

### 4.4 Understanding Gateway Status

```bash
# Get full status
kubectl get gateway -n demo demo-gateway -o yaml
```

**Status Conditions:**

```yaml
status:
  addresses:
  - type: Hostname
    value: k8s-demo-demogat-abc123-1234567890.us-east-1.elb.amazonaws.com
  
  conditions:
  - type: Accepted
    status: "True"
    reason: Accepted
    message: "Gateway is accepted"
    lastTransitionTime: "2026-12-01T10:00:00Z"
  
  - type: Programmed
    status: "True"
    reason: Programmed
    message: "Gateway is programmed"
    lastTransitionTime: "2026-12-01T10:01:30Z"
  
  listeners:
  - name: http
    supportedKinds:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
    attachedRoutes: 0
    conditions:
    - type: Accepted
      status: "True"
    - type: Programmed
      status: "True"
    - type: ResolvedRefs
      status: "True"
```

**Condition Meanings:**

| Condition | Status | Meaning |
|-----------|--------|---------|
| **Accepted** | True | Controller accepted the Gateway configuration |
| **Accepted** | False | Configuration invalid or rejected |
| **Programmed** | True | Gateway is configured and ready to route traffic |
| **Programmed** | False | Still provisioning or error occurred |

**Listener Status:**
- **`attachedRoutes: 0`**: No routes attached yet (we'll add one next)
- **`supportedKinds`**: Which Route types can attach (HTTPRoute for HTTP listener)

### 4.5 Check AWS Load Balancer

```bash
# Get the ALB hostname
ALB_HOSTNAME=$(kubectl get gateway -n demo demo-gateway -o jsonpath='{.status.addresses[0].value}')
echo "ALB Hostname: $ALB_HOSTNAME"

# Check in AWS CLI
aws elbv2 describe-load-balancers --query 'LoadBalancers[*].[LoadBalancerName,DNSName,State.Code]' --output table

# Check target groups
aws elbv2 describe-target-groups --query 'TargetGroups[*].[TargetGroupName,Protocol,Port]' --output table
```

**What AWS Created:**
- Application Load Balancer (ALB)
- Listener on port 80
- Security groups
- Target groups (created when HTTPRoute is added)

---

## 5. Create HTTPRoute

### 5.1 HTTPRoute YAML

**File: `manifests/05-httproute.yaml`**

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: demo-route
  namespace: demo
spec:
  parentRefs:
  - name: demo-gateway
    namespace: demo
  
  hostnames:
  - "demo.example.com"
  
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: "/"
    backendRefs:
    - name: demo-service
      port: 80
```

### 5.2 Field-by-Field Explanation

**`apiVersion: gateway.networking.k8s.io/v1`**
- HTTPRoute is v1 stable

**`kind: HTTPRoute`**
- HTTP-specific routing rules
- Can only attach to HTTP/HTTPS listeners

**`metadata.name: demo-route`**
- Name of this route

**`metadata.namespace: demo`**
- Route namespace
- Must match Gateway namespace (we set `from: Same`)

**`spec.parentRefs`**
- Which Gateway(s) this route attaches to
- Array: can attach to multiple Gateways

**`parentRefs[0].name: demo-gateway`**
- Gateway name to attach to

**`parentRefs[0].namespace: demo`**
- Gateway namespace
- Required if Gateway is in different namespace

**`spec.hostnames`**
- Array of hostnames this route handles
- Incoming requests with Host header matching these will use this route
- Supports wildcards: `*.example.com`

**`spec.rules`**
- Array of routing rules
- Rules are evaluated in order
- First matching rule is used

**Rule Components:**

**`matches`**
- Array of match conditions
- Request must match ALL conditions in a match
- If multiple matches, request matching ANY match uses this rule

**`matches[0].path`**
- Path matching criteria

**`path.type`**
- **`PathPrefix`**: Match if request path starts with value
- **`Exact`**: Match if request path exactly equals value
- **`RegularExpression`**: Match using regex (implementation-specific)

**`path.value`**
- Path to match
- For PathPrefix: "/api" matches "/api", "/api/users", "/api/v1/users"
- For Exact: "/api" matches only "/api"

**`backendRefs`**
- Array of backend services
- Traffic is distributed across backends (can specify weights)

**`backendRefs[0].name: demo-service`**
- Kubernetes Service name
- Must exist in same namespace (unless ReferenceGrant allows cross-namespace)

**`backendRefs[0].port: 80`**
- Service port to send traffic to
- Must match a port exposed by the Service

### 5.3 Apply and Verify

```bash
# Apply HTTPRoute
kubectl apply -f manifests/05-httproute.yaml

# Verify
kubectl get httproute -n demo

# Detailed view
kubectl describe httproute -n demo demo-route

# Check Gateway now shows attached route
kubectl get gateway -n demo demo-gateway -o yaml | grep attachedRoutes
```

**Expected Output:**

```
NAME         HOSTNAMES              AGE
demo-route   ["demo.example.com"]   10s
```

### 5.4 Understanding HTTPRoute Status

```bash
# Get full status
kubectl get httproute -n demo demo-route -o yaml
```

**Status:**

```yaml
status:
  parents:
  - parentRef:
      name: demo-gateway
      namespace: demo
    controllerName: gateway.networking.k8s.io/aws-alb-controller
    conditions:
    - type: Accepted
      status: "True"
      reason: Accepted
      message: "Route accepted"
    
    - type: ResolvedRefs
      status: "True"
      reason: ResolvedRefs
      message: "All backend references resolved"
```

**Condition Meanings:**

| Condition | Status | Meaning |
|-----------|--------|---------|
| **Accepted** | True | Route attached to Gateway successfully |
| **Accepted** | False | Route rejected (check allowedRoutes, namespace) |
| **ResolvedRefs** | True | All backend Services found |
| **ResolvedRefs** | False | Service not found or invalid |

**If Accepted = False:**
- Check Gateway's `allowedRoutes` configuration
- Verify namespaces match if `from: Same`
- Check parentRef references correct Gateway

**If ResolvedRefs = False:**
- Verify Service exists: `kubectl get svc -n demo demo-service`
- Check Service name spelling
- Verify port matches Service port

### 5.5 Check Updated AWS Resources

```bash
# Target groups should now be created
aws elbv2 describe-target-groups

# Check target health
TG_ARN=$(aws elbv2 describe-target-groups --query 'TargetGroups[0].TargetGroupArn' --output text)
aws elbv2 describe-target-health --target-group-arn $TG_ARN
```

---

## 6. Verify and Test

### 6.1 Get Load Balancer Hostname

```bash
# Get ALB hostname
ALB_HOSTNAME=$(kubectl get gateway -n demo demo-gateway -o jsonpath='{.status.addresses[0].value}')
echo "Load Balancer: $ALB_HOSTNAME"
```

### 6.2 Configure DNS (Option 1: Route 53)

```bash
# If you have Route 53 hosted zone
HOSTED_ZONE_ID="your-zone-id"
DOMAIN="demo.example.com"

# Create A record (alias to ALB)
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

# Wait for DNS propagation (1-2 minutes)
sleep 60
```

### 6.3 Configure DNS (Option 2: Local Testing)

```bash
# For testing without DNS, use curl with Host header
curl -H "Host: demo.example.com" http://$ALB_HOSTNAME
```

### 6.4 Test Application

```bash
# Option 1: With DNS configured
curl http://demo.example.com

# Option 2: With Host header
curl -H "Host: demo.example.com" http://$ALB_HOSTNAME

# Multiple requests to see load balancing
for i in {1..5}; do
  echo "Request $i:"
  curl -s -H "Host: demo.example.com" http://$ALB_HOSTNAME | grep "Server name"
  echo ""
done
```

**Expected Output:**

```html
Server address: 10.244.1.5:8080
Server name: demo-app-7d9f8c8b6f-abc12
...

Request 1:
Server name: demo-app-7d9f8c8b6f-abc12

Request 2:
Server name: demo-app-7d9f8c8b6f-def34

Request 3:
Server name: demo-app-7d9f8c8b6f-ghi56
```

**Observation:** Requests are load balanced across the 3 pods!

### 6.5 Verification Checklist

```bash
# 1. All resources exist
kubectl get gatewayclass aws-alb
kubectl get gateway -n demo demo-gateway
kubectl get httproute -n demo demo-route
kubectl get svc -n demo demo-service
kubectl get pods -n demo

# 2. Gateway is Programmed
kubectl get gateway -n demo demo-gateway -o jsonpath='{.status.conditions[?(@.type=="Programmed")].status}'
# Should output: True

# 3. HTTPRoute is Accepted
kubectl get httproute -n demo demo-route -o jsonpath='{.status.parents[0].conditions[?(@.type=="Accepted")].status}'
# Should output: True

# 4. Service has endpoints
kubectl get endpoints -n demo demo-service

# 5. Pods are Ready
kubectl get pods -n demo -l app=demo-app

# 6. Application responds
curl -H "Host: demo.example.com" http://$ALB_HOSTNAME
```

---

## 7. Complete Request Flow

### 7.1 Step-by-Step Flow

```
1. Client Request
   │
   └─> User types: http://demo.example.com
   
2. DNS Resolution
   │
   └─> DNS returns: k8s-demo-demogat-abc123.us-east-1.elb.amazonaws.com
   
3. Request Reaches ALB
   │
   ├─> ALB checks listener rules
   ├─> Listener: Port 80 (HTTP)
   └─> Host header: demo.example.com
   
4. ALB Routes to Target Group
   │
   ├─> Target Group created by AWS Gateway API Controller
   ├─> Targets: EKS worker nodes
   └─> Health checks: Passing
   
5. Request Reaches EKS Node
   │
   └─> NodePort or IP mode (depends on configuration)
   
6. kube-proxy or AWS VPC CNI
   │
   ├─> Looks up Service: demo-service
   ├─> Gets endpoints: 3 Pod IPs
   └─> Load balances to one Pod
   
7. Request Reaches Pod
   │
   ├─> Pod IP: 10.244.1.5
   ├─> Container: nginx
   └─> Port: 8080
   
8. Application Processes Request
   │
   └─> nginx-demos/hello responds
   
9. Response Flows Back
   │
   └─> Pod → Node → ALB → Client
```

### 7.2 How Gateway API Orchestrates This

**When you created the Gateway:**
1. AWS Load Balancer Controller detected Gateway
2. Controller called AWS API to create ALB
3. ALB provisioned in your VPC
4. Security groups configured
5. Listener created on port 80

**When you created the HTTPRoute:**
1. Controller detected HTTPRoute
2. Controller read: hostname, path, backend Service
3. Controller created Target Group in AWS
4. Controller added EKS nodes as targets
5. Controller created ALB listener rule:
   - Host: demo.example.com
   - Path: /*
   - Action: Forward to Target Group

**How Traffic Actually Flows:**
- ALB doesn't know about Pods directly
- ALB sends traffic to EKS nodes (target group)
- Kubernetes networking (kube-proxy/CNI) routes to Pods
- Service load balances across Pod IPs

---

## 8. Troubleshooting

### 8.1 Gateway Not Programmed

**Symptom:**
```bash
kubectl get gateway -n demo demo-gateway
# PROGRAMMED = False or stuck in Unknown
```

**Checks:**

```bash
# 1. Check Gateway conditions
kubectl describe gateway -n demo demo-gateway

# 2. Check controller logs
kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=50

# 3. Check events
kubectl get events -n demo --field-selector involvedObject.name=demo-gateway

# 4. Verify GatewayClass is Accepted
kubectl get gatewayclass aws-alb

# 5. Check AWS API permissions
# Controller needs ELB, EC2, IAM permissions
kubectl describe sa aws-load-balancer-controller -n kube-system
```

**Common Causes:**
- IAM permissions missing
- VPC configuration issues
- Subnet tags missing (EKS requires specific tags)
- Security group issues

### 8.2 HTTPRoute Not Accepted

**Symptom:**
```bash
kubectl get httproute -n demo demo-route
# Check status
kubectl describe httproute -n demo demo-route
# Shows Accepted = False
```

**Checks:**

```bash
# 1. Check HTTPRoute status
kubectl get httproute -n demo demo-route -o yaml

# 2. Verify Gateway exists
kubectl get gateway -n demo demo-gateway

# 3. Check namespace matches
kubectl get gateway -n demo demo-gateway -o yaml | grep -A5 allowedRoutes

# 4. Verify parentRef is correct
kubectl get httproute -n demo demo-route -o yaml | grep -A5 parentRefs
```

**Common Causes:**
- Gateway's `allowedRoutes.namespaces.from: Same` but route in different namespace
- parentRef name or namespace mismatch
- Gateway not Programmed yet

### 8.3 Backend Refs Not Resolved

**Symptom:**
```bash
kubectl describe httproute -n demo demo-route
# Shows ResolvedRefs = False
```

**Checks:**

```bash
# 1. Check Service exists
kubectl get svc -n demo demo-service

# 2. Check Service has endpoints
kubectl get endpoints -n demo demo-service

# 3. Verify port matches
kubectl get svc -n demo demo-service -o yaml | grep -A5 ports
kubectl get httproute -n demo demo-route -o yaml | grep -A5 backendRefs

# 4. Check pods are running
kubectl get pods -n demo -l app=demo-app
```

**Common Causes:**
- Service doesn't exist
- Service name typo
- Port mismatch
- No pods matching Service selector

### 8.4 Application Not Responding

**Symptom:**
```bash
curl -H "Host: demo.example.com" http://$ALB_HOSTNAME
# Timeout or 503 error
```

**Checks:**

```bash
# 1. Check target health in AWS
aws elbv2 describe-target-health --target-group-arn $TG_ARN

# 2. Check pods are Ready
kubectl get pods -n demo -l app=demo-app

# 3. Check Service endpoints
kubectl get endpoints -n demo demo-service

# 4. Test Service directly (from within cluster)
kubectl run test --rm -it --image=curlimages/curl -n demo -- curl http://demo-service

# 5. Check pod logs
kubectl logs -n demo -l app=demo-app

# 6. Check security groups
# EKS nodes must allow traffic from ALB
```

**Common Causes:**
- Pods not Ready
- Security group blocking traffic
- Healthcheck failing
- Application not listening on correct port

### 8.5 Useful Debugging Commands

```bash
# Full Gateway status
kubectl get gateway -n demo demo-gateway -o yaml

# Full HTTPRoute status
kubectl get httproute -n demo demo-route -o yaml

# All events in namespace
kubectl get events -n demo --sort-by='.lastTimestamp'

# Controller logs
kubectl logs -n kube-system deployment/aws-load-balancer-controller -f

# AWS load balancers
aws elbv2 describe-load-balancers

# AWS target groups
aws elbv2 describe-target-groups

# Target health
aws elbv2 describe-target-health --target-group-arn <arn>

# Test from pod
kubectl run debug --rm -it --image=nicolaka/netshoot -n demo -- bash
```

---

## 🎯 Key Takeaways

1. **Gateway API has three layers**:
   - GatewayClass (controller definition)
   - Gateway (load balancer instance)
   - HTTPRoute (routing rules)

2. **Status conditions are critical**:
   - Always check Accepted and Programmed
   - Read condition messages for errors

3. **AWS provisions real infrastructure**:
   - ALB takes 1-2 minutes to provision
   - Target groups created for each backend
   - Security groups must allow traffic

4. **Request flow**:
   - Client → DNS → ALB → Target Group → Node → Service → Pod

5. **Troubleshooting order**:
   - GatewayClass Accepted?
   - Gateway Programmed?
   - HTTPRoute Accepted?
   - ResolvedRefs True?
   - Target health in AWS?

---

## 📝 Lab Exercise

**Challenge:** Deploy a second application

1. Create new Deployment: `demo-app-v2`
2. Create new Service: `demo-service-v2`
3. Create new HTTPRoute with hostname: `v2.demo.example.com`
4. Test both applications work through same Gateway

**Bonus:** Create HTTPRoute with path-based routing:
- `/v1` → demo-service
- `/v2` → demo-service-v2

---

**Next Module:** [Module 05: Hosting Multiple Applications](../module-05-multiple-applications/README.md)
