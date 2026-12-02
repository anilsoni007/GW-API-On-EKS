# Kubernetes Gateway API - Complete Learning Program

## 🎯 Program Goal
Master Kubernetes Gateway API deeply enough to design and operate a secure, scalable, observable, multi-tenant, production-grade Kubernetes application networking platform on AWS EKS.

## 📋 Program Structure

This comprehensive learning program is organized into 11 modules, progressively building from foundational concepts to production-grade implementations.

### Current Environment
- **Platform**: AWS EKS Cluster
- **Current Setup**: ALB Ingress Controller
- **DNS Provider**: AWS Route 53
- **Domain**: Available (to be configured)

## 🗂️ Module Overview

### [Module 01: Understanding the Problem – Why Gateway API?](./module-01-why-gateway-api/README.md)
- Evolution of Kubernetes application exposure
- ClusterIP, NodePort, LoadBalancer services
- Ingress API and controllers
- NGINX Ingress Controller internals
- Limitations and problems with traditional Ingress
- Introduction to Gateway API
- Architecture comparisons

### [Module 02: Gateway API Architecture and Core Concepts](./module-02-architecture-concepts/README.md)
- Complete Gateway API architecture
- Core resources deep dive
- Separation of concerns and responsibilities
- Request flow and traffic patterns
- Resource relationships and dependencies

### [Module 03: Implementation Selection and Lab Setup](./module-03-lab-environment/README.md)
- Gateway API implementations comparison
- Implementation selection for EKS
- Complete lab environment setup
- Prerequisites and tool installation
- Verification and troubleshooting

### [Module 04: First End-to-End Implementation](./module-04-first-implementation/README.md)
- Deploy first working application
- GatewayClass, Gateway, HTTPRoute
- Line-by-line YAML explanation
- Status verification and conditions
- Complete traffic flow analysis

### [Module 05: Hosting Multiple Applications](./module-05-multiple-applications/README.md)
- Multi-application architecture
- Shared Gateway patterns
- Multi-namespace deployments
- Centralized vs decentralized management
- Enterprise scenarios

### [Module 06: Advanced HTTP Routing](./module-06-advanced-routing/README.md)
- Path and host-based routing
- Header and query parameter routing
- HTTP method routing
- Request/response modification
- Redirects, rewrites, mirroring
- Weighted routing and timeouts
- gRPC routing

### [Module 07: TLS, SSL, and Certificate Management](./module-07-tls-certificates/README.md)
- TLS fundamentals
- cert-manager integration
- Let's Encrypt with Route 53
- Multiple domain configuration
- Cross-namespace certificates
- Production TLS architecture

### [Module 08: Advanced Traffic Management](./module-08-traffic-management/README.md)
- Canary deployments
- Blue-green deployments
- A/B testing
- Traffic mirroring
- Fault tolerance and retries

### [Module 09: Multi-Tenancy and Security](./module-09-multi-tenancy-security/README.md)
- Multi-team architecture
- ReferenceGrant and RBAC
- Cross-namespace references
- Security boundaries
- Network policies
- Security testing

### [Module 10: Multi-Protocol Support](./module-10-multi-protocol/README.md)
- HTTP/HTTPS routing
- gRPC routing
- TCP routing
- TLS routing
- UDP routing (if supported)

### [Module 11: Migration from ALB Ingress Controller](./module-11-migration-alb/README.md)
- Migration strategy and planning
- Feature mapping ALB → Gateway API
- Step-by-step migration labs
- Rollback procedures
- Production migration checklist

## 🚀 Getting Started

1. **Prerequisites**
   - AWS EKS cluster (running and accessible)
   - kubectl configured
   - AWS CLI configured
   - Route 53 hosted zone
   - Domain name
   - Basic Kubernetes knowledge

2. **Clone and Setup**
   ```bash
   cd "d:\GW API on EKS Cluster"
   # Follow Module 03 for complete environment setup
   ```

3. **Learning Path**
   - Follow modules sequentially
   - Complete all labs in each module
   - Verify understanding before proceeding
   - Keep notes on implementation-specific behaviors

## 📚 Documentation Structure

Each module contains:
- `README.md` - Module overview and theory
- `labs/` - Hands-on practical exercises
- `manifests/` - Kubernetes YAML files
- `diagrams/` - Architecture and flow diagrams
- `notes.md` - Implementation-specific notes
- `troubleshooting.md` - Common issues and solutions

## 🔧 Recommended Implementation

Based on your EKS environment and ALB Ingress Controller experience, we recommend:

**AWS Gateway API Controller** (formerly AWS Load Balancer Controller with Gateway API support)

**Why?**
- Native AWS integration (ALB/NLB)
- Smooth migration path from ALB Ingress Controller
- Production-ready and widely adopted on EKS
- Excellent AWS service integration
- Strong community support

**Alternative**: Envoy Gateway or Istio (if you need more advanced features)

See Module 03 for detailed comparison and selection rationale.

## 📊 Progress Tracking

- [ ] Module 01: Understanding the Problem
- [ ] Module 02: Architecture and Concepts
- [ ] Module 03: Lab Environment Setup
- [ ] Module 04: First Implementation
- [ ] Module 05: Multiple Applications
- [ ] Module 06: Advanced HTTP Routing
- [ ] Module 07: TLS and Certificates
- [ ] Module 08: Traffic Management
- [ ] Module 09: Multi-Tenancy and Security
- [ ] Module 10: Multi-Protocol Support
- [ ] Module 11: Migration from ALB

## 🎓 Learning Outcomes

By completing this program, you will be able to:

✅ Explain the evolution and architecture of Kubernetes networking  
✅ Design multi-tenant Gateway API architectures  
✅ Implement secure TLS termination and certificate management  
✅ Configure advanced traffic management patterns  
✅ Migrate production workloads from Ingress to Gateway API  
✅ Troubleshoot Gateway API issues effectively  
✅ Apply security best practices and RBAC  
✅ Operate production-grade Kubernetes networking platforms  

## 📖 Additional Resources

- [Kubernetes Gateway API Official Documentation](https://gateway-api.sigs.k8s.io/)
- [AWS Load Balancer Controller Documentation](https://kubernetes-sigs.github.io/aws-load-balancer-controller/)
- [Gateway API Conformance Reports](https://gateway-api.sigs.k8s.io/implementations/)
- [cert-manager Documentation](https://cert-manager.io/docs/)

## 🤝 Contributing

Feel free to add your own notes, diagrams, and learnings to each module as you progress.

---

**Last Updated**: December 2026  
**Program Version**: 1.0  
**Target Platform**: AWS EKS with Gateway API
