# Kubernetes Gateway API - Quick Reference Guide

## 🎯 Essential Commands

### Gateway API Resources

```bash
# List all Gateway API resources
kubectl get gatewayclass,gateway,httproute --all-namespaces

# Get GatewayClasses
kubectl get gatewayclass
kubectl describe gatewayclass <name>

# Get Gateways
kubectl get gateway -A
kubectl describe gateway <name> -n <namespace>

# Get HTTPRoutes
kubectl get httproute -A
kubectl describe httproute <name> -n <namespace>

# Get all routes (HTTP, gRPC, TCP, TLS, UDP)
kubectl get httproute,grpcroute,tcproute,tlsroute,udproute -A
```

### Status Checking

```bash
# Check Gateway status
kubectl get gateway <name> -n <namespace> -o yaml | grep -A 10 status

# Check HTTPRoute status
kubectl get httproute <name> -n <namespace> -o yaml | grep -A 10 status

# Check conditions
kubectl get gateway <name> -n <namespace> -o jsonpath='{.status.conditions[*]}{"\n"}'
```

### Installation Verification

```bash
# Check Gateway API CRDs
kubectl get crd | grep gateway

# Check AWS Load Balancer Controller
kubectl get deployment -n kube-system aws-load-balancer-controller
kubectl logs -n kube-system deployment/aws-load-balancer-controller

# Check cert-manager
kubectl get pods -n cert-manager
kubectl logs -n cert-manager deployment/cert-manager
```

### Troubleshooting

```bash
# Check events
kubectl get events --all-namespaces --sort-by='.lastTimestamp' | grep -i gateway

# Check events for specific resource
kubectl describe gateway <name> -n <namespace>
kubectl describe httproute <name> -n <namespace>

# Check AWS load balancers
aws elbv2 describe-load-balancers --query 'LoadBalancers[*].[LoadBalancerName,DNSName,State.Code]' --output table

# Check target groups
aws elbv2 describe-target-groups --query 'TargetGroups[*].[TargetGroupName,TargetType,Protocol,Port]' --output table

# Check target health
aws elbv2 describe-target-health --target-group-arn <arn>
```

---

## 📋 Resource Templates

### GatewayClass

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: aws-alb
spec:
  controllerName: gateway.networking.k8s.io/aws-alb-controller
  description: "AWS Application Load Balancer"
```

### Gateway - HTTP Only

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
    allowedRoutes:
      namespaces:
        from: All
```

### Gateway - HTTPS with TLS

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
      - name: tls-cert
        namespace: gateway-system
    allowedRoutes:
      namespaces:
        from: All
```

### Gateway - HTTP + HTTPS

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: production-gateway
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
      - name: tls-cert
    allowedRoutes:
      namespaces:
        from: All
```

### HTTPRoute - Basic

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app-route
  namespace: default
spec:
  parentRefs:
  - name: http-gateway
    namespace: default
  hostnames:
  - "app.example.com"
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: app-service
      port: 80
```

### HTTPRoute - Path-Based Routing

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app-route
  namespace: default
spec:
  parentRefs:
  - name: http-gateway
  hostnames:
  - "app.example.com"
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /api
    backendRefs:
    - name: api-service
      port: 8080
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: frontend-service
      port: 80
```

### HTTPRoute - Header-Based Routing

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app-route
  namespace: default
spec:
  parentRefs:
  - name: http-gateway
  hostnames:
  - "app.example.com"
  rules:
  # Route requests with header "version: v2" to v2 service
  - matches:
    - headers:
      - name: version
        value: v2
    backendRefs:
    - name: app-v2-service
      port: 80
  # Default route
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: app-service
      port: 80
```

### HTTPRoute - Weighted Traffic (Canary)

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app-route
  namespace: default
spec:
  parentRefs:
  - name: http-gateway
  hostnames:
  - "app.example.com"
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: app-v1-service
      port: 80
      weight: 90  # 90% traffic to v1
    - name: app-v2-service
      port: 80
      weight: 10  # 10% traffic to v2
```

### HTTPRoute - HTTP Redirect to HTTPS

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: redirect-to-https
  namespace: default
spec:
  parentRefs:
  - name: production-gateway
    sectionName: http  # Attach to HTTP listener
  hostnames:
  - "app.example.com"
  rules:
  - filters:
    - type: RequestRedirect
      requestRedirect:
        scheme: https
        statusCode: 301
```

### HTTPRoute - Request Modification

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app-route
  namespace: default
spec:
  parentRefs:
  - name: http-gateway
  hostnames:
  - "app.example.com"
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    filters:
    # Add request header
    - type: RequestHeaderModifier
      requestHeaderModifier:
        add:
        - name: X-Custom-Header
          value: custom-value
        remove:
        - X-Internal-Header
    # Add response header
    - type: ResponseHeaderModifier
      responseHeaderModifier:
        add:
        - name: X-Server
          value: gateway-api
    backendRefs:
    - name: app-service
      port: 80
```

### ReferenceGrant - Cross-Namespace

```yaml
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: allow-gateway-to-secret
  namespace: app-namespace
spec:
  from:
  - group: gateway.networking.k8s.io
    kind: Gateway
    namespace: gateway-system
  to:
  - group: ""
    kind: Secret
```

---

## 🔐 cert-manager Templates

### ClusterIssuer - Let's Encrypt (HTTP-01)

```yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: your-email@example.com
    privateKeySecretRef:
      name: letsencrypt-prod
    solvers:
    - http01:
        gatewayHTTPRoute:
          parentRefs:
          - name: production-gateway
            namespace: gateway-system
```

### ClusterIssuer - Let's Encrypt (DNS-01 with Route 53)

```yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-dns
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: your-email@example.com
    privateKeySecretRef:
      name: letsencrypt-dns
    solvers:
    - selector:
        dnsZones:
        - "example.com"
      dns01:
        route53:
          region: us-east-1
          hostedZoneID: Z1234567890ABC
```

### Certificate

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: app-example-com
  namespace: gateway-system
spec:
  secretName: app-example-com-tls
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer
  dnsNames:
  - app.example.com
  - www.app.example.com
```

### Certificate - Wildcard

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: wildcard-example-com
  namespace: gateway-system
spec:
  secretName: wildcard-example-com-tls
  issuerRef:
    name: letsencrypt-dns
    kind: ClusterIssuer
  dnsNames:
  - "*.example.com"
  - example.com
```

---

## 🔍 Status Conditions

### Gateway Status Conditions

| Condition | Status | Meaning |
|-----------|--------|---------|
| **Accepted** | True | Controller accepted the Gateway |
| **Accepted** | False | Gateway rejected (check reason) |
| **Programmed** | True | Gateway configured and ready |
| **Programmed** | False | Gateway not ready yet |

### HTTPRoute Status Conditions

| Condition | Status | Meaning |
|-----------|--------|---------|
| **Accepted** | True | Route attached to Gateway successfully |
| **Accepted** | False | Route rejected (check reason) |
| **ResolvedRefs** | True | All backend references resolved |
| **ResolvedRefs** | False | Some backend refs not found |

### Listener Status

| Condition | Status | Meaning |
|-----------|--------|---------|
| **Accepted** | True | Listener configuration valid |
| **Programmed** | True | Listener ready to accept traffic |
| **ResolvedRefs** | True | TLS certificate found |
| **Conflicted** | True | Listener conflicts with another |

---

## 🎯 Common Patterns

### Pattern 1: Simple Application Exposure

```yaml
# 1. Gateway
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: simple-gateway
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: http
    protocol: HTTP
    port: 80
---
# 2. HTTPRoute
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app-route
spec:
  parentRefs:
  - name: simple-gateway
  hostnames:
  - "app.example.com"
  rules:
  - backendRefs:
    - name: app-service
      port: 80
```

### Pattern 2: Multiple Applications, One Gateway

```yaml
# Gateway (shared)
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
        from: All
---
# HTTPRoute for app1
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app1-route
  namespace: team-a
spec:
  parentRefs:
  - name: shared-gateway
    namespace: gateway-system
  hostnames:
  - "app1.example.com"
  rules:
  - backendRefs:
    - name: app1-service
      port: 80
---
# HTTPRoute for app2
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app2-route
  namespace: team-b
spec:
  parentRefs:
  - name: shared-gateway
    namespace: gateway-system
  hostnames:
  - "app2.example.com"
  rules:
  - backendRefs:
    - name: app2-service
      port: 80
```

### Pattern 3: Canary Deployment

```yaml
# HTTPRoute with weighted traffic
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: canary-route
spec:
  parentRefs:
  - name: gateway
  hostnames:
  - "app.example.com"
  rules:
  - backendRefs:
    - name: app-stable
      port: 80
      weight: 90
    - name: app-canary
      port: 80
      weight: 10
```

---

## 🛠️ Troubleshooting Flowchart

```
Is Gateway Programmed?
│
├─ No → Check Gateway conditions
│       kubectl describe gateway <name>
│       Check controller logs
│       Verify GatewayClass
│
└─ Yes → Is HTTPRoute Accepted?
         │
         ├─ No → Check HTTPRoute conditions
         │       kubectl describe httproute <name>
         │       Check parentRefs
         │       Check allowedRoutes on Gateway
         │
         └─ Yes → Are backends ResolvedRefs?
                  │
                  ├─ No → Check Service exists
                  │       kubectl get svc <name>
                  │       Check namespace
                  │       Check ReferenceGrant if cross-namespace
                  │
                  └─ Yes → Check AWS load balancer
                           aws elbv2 describe-load-balancers
                           Check target health
                           Check security groups
                           Test with curl
```

---

## 📊 Comparison: Ingress vs Gateway API

| Feature | Ingress | Gateway API |
|---------|---------|-------------|
| **Resource Model** | Single resource | GatewayClass + Gateway + Route |
| **Role Separation** | No | Yes |
| **Hostname Routing** | Yes | Yes |
| **Path Routing** | Yes | Yes |
| **Header Routing** | No (annotations) | Yes (native) |
| **Weight-Based Traffic** | No | Yes |
| **Request Modification** | Annotations | Native |
| **TLS** | Yes | Yes (more flexible) |
| **Cross-Namespace** | Limited | ReferenceGrant |
| **Protocols** | HTTP/HTTPS | HTTP/HTTPS/gRPC/TCP/TLS/UDP |
| **Portable** | No (annotations vary) | Yes |

---

## 🔗 Useful Links

- **Gateway API Official**: https://gateway-api.sigs.k8s.io/
- **API Reference**: https://gateway-api.sigs.k8s.io/reference/spec/
- **AWS Load Balancer Controller**: https://kubernetes-sigs.github.io/aws-load-balancer-controller/
- **cert-manager**: https://cert-manager.io/docs/
- **Kubernetes Slack**: kubernetes.slack.com (#gateway-api)

---

## 💡 Tips

1. **Always check status conditions first**
   ```bash
   kubectl describe gateway <name>
   kubectl describe httproute <name>
   ```

2. **Use watch to see real-time updates**
   ```bash
   kubectl get gateway <name> -w
   ```

3. **Check controller logs for details**
   ```bash
   kubectl logs -n kube-system deployment/aws-load-balancer-controller -f
   ```

4. **Test DNS resolution**
   ```bash
   nslookup app.example.com
   dig app.example.com
   ```

5. **Test from within cluster first**
   ```bash
   kubectl run test --rm -it --image=curlimages/curl -- curl http://app.example.com
   ```

6. **Check AWS Console** for load balancer details, target groups, and health checks

---

**Last Updated:** December 2026  
**Version:** 1.0
