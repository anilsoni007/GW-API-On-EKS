# Module 03: Implementation Selection and Lab Environment Setup

## 🎯 Learning Objectives

By the end of this module, you will be able to:
- Compare Gateway API implementations
- Select the right implementation for your EKS cluster
- Install and configure AWS Gateway API Controller
- Set up cert-manager for certificate management
- Configure Route 53 integration
- Verify the complete installation
- Troubleshoot common setup issues

## 📚 Table of Contents

1. [Implementation Comparison](#1-implementation-comparison)
2. [Recommendation for EKS](#2-recommendation-for-eks)
3. [Prerequisites](#3-prerequisites)
4. [Installation Steps](#4-installation-steps)
5. [Verification](#5-verification)
6. [Troubleshooting](#6-troubleshooting)

---

## 1. Implementation Comparison

### 1.1 Quick Comparison Table

| Implementation | Proxy | Complexity | EKS Support | Maturity | Best For |
|----------------|-------|------------|-------------|----------|----------|
| **AWS Gateway API Controller** | AWS ALB/NLB | Low | ⭐⭐⭐⭐⭐ | Medium | **EKS clusters (Recommended)** |
| **Envoy Gateway** | Envoy | Medium | ⭐⭐⭐⭐ | Medium | Advanced features, cloud-agnostic |
| **Istio** | Envoy | High | ⭐⭐⭐⭐ | High | Service mesh needs |
| **NGINX Gateway Fabric** | NGINX | Low | ⭐⭐⭐⭐ | Medium | NGINX users |
| **Cilium** | eBPF | Medium | ⭐⭐⭐ | Medium | Already using Cilium CNI |

### 1.2 AWS Gateway API Controller

**What it is:**
- Official AWS implementation
- Provisions AWS Application Load Balancer (ALB) or Network Load Balancer (NLB)
- Evolution of ALB Ingress Controller

**Architecture:**

```
Gateway API Resources
        ↓
AWS Gateway API Controller (Pod in EKS)
        ↓
AWS API calls
        ↓
AWS ALB/NLB (provisioned in AWS)
        ↓
Target Groups → EKS Nodes → Pods
```

**Pros:**
- ✅ Native AWS integration
- ✅ Familiar for ALB Ingress Controller users
- ✅ No in-cluster proxy pods needed
- ✅ Uses AWS managed load balancers
- ✅ Smooth migration path
- ✅ AWS support available
- ✅ Cost-effective (pay for AWS LB only)

**Cons:**
- ❌ AWS-specific (not portable)
- ❌ Limited to AWS ALB/NLB capabilities
- ❌ Gateway API support is newer (still maturing)

**When to use:**
- ✅ Running on AWS EKS
- ✅ Want to leverage AWS infrastructure
- ✅ Migrating from ALB Ingress Controller
- ✅ Need AWS service integration
- ✅ **YOUR USE CASE**

### 1.3 Envoy Gateway (Alternative)

**What it is:**
- Official Envoy-based Gateway API implementation
- In-cluster Envoy proxy pods
- CNCF project

**Architecture:**

```
Gateway API Resources
        ↓
Envoy Gateway Controller (Pod)
        ↓
Envoy Proxy Pods (xDS configuration)
        ↓
Backend Services/Pods
```

**Pros:**
- ✅ Cloud-agnostic
- ✅ Feature-rich (all Envoy capabilities)
- ✅ Excellent observability
- ✅ Active development
- ✅ Better Gateway API conformance

**Cons:**
- ❌ Requires in-cluster proxy resources
- ❌ More complex than AWS solution
- ❌ Requires separate load balancer service

**When to use:**
- Need advanced routing features
- Want cloud portability
- Plan to run multi-cloud
- Need features not in AWS controller

---

## 2. Recommendation for EKS

### 🎯 Primary Recommendation: AWS Gateway API Controller

**Why:**

1. **You're already on EKS**
   - Native integration
   - Leverages existing AWS infrastructure

2. **Smooth migration from ALB Ingress Controller**
   - Similar concepts
   - Familiar architecture
   - AWS-specific features available

3. **Operational simplicity**
   - Managed AWS load balancers
   - No in-cluster proxy management
   - AWS support

4. **Cost-effective**
   - Pay for AWS LB only
   - No additional cluster resources for proxy

### Decision Matrix

**Choose AWS Gateway API Controller if:**
- ✅ Running on EKS (you are)
- ✅ Using ALB Ingress Controller today (you are)
- ✅ Want operational simplicity
- ✅ OK with AWS-specific solution
- ✅ Want to minimize cluster resource usage

**Choose Envoy Gateway if:**
- Need advanced routing features beyond AWS ALB capabilities
- Plan to migrate to multi-cloud
- Need better Gateway API conformance
- Want cloud-agnostic solution

**For this learning program, we'll use AWS Gateway API Controller as primary with notes on Envoy Gateway for comparison.**

---

## 3. Prerequisites

### 3.1 Checklist

#### Required

- [ ] **AWS EKS Cluster**
  - Running and accessible
  - Kubernetes version: 1.27+ recommended
  - Worker nodes available

- [ ] **kubectl**
  - Version 1.27+ recommended
  - Configured to access your EKS cluster

- [ ] **AWS CLI**
  - Version 2.x
  - Configured with credentials
  - Permissions for EKS, EC2, ELB, Route53, ACM

- [ ] **AWS Route 53**
  - Hosted zone created
  - Domain or subdomain available

- [ ] **Domain Name**
  - Domain you can configure
  - DNS pointed to Route 53

- [ ] **IAM Permissions**
  - Create/manage load balancers
  - Create/manage target groups
  - Create/manage security groups
  - Manage Route53 records
  - Manage ACM certificates (optional)

#### Recommended

- [ ] **Helm** (v3.x)
- [ ] **jq** (JSON processor)
- [ ] **curl** (testing)
- [ ] **openssl** (certificate generation)

### 3.2 Verify Prerequisites

```bash
# Check kubectl
kubectl version --client
kubectl cluster-info

# Check AWS CLI
aws --version
aws sts get-caller-identity

# Check EKS cluster
export CLUSTER_NAME="your-cluster-name"
export AWS_REGION="your-region"

kubectl get nodes
kubectl get pods -A

# Check Route 53
aws route53 list-hosted-zones

# Check Helm
helm version

# Check jq
jq --version
```

### 3.3 Environment Variables

Set these for the installation:

```bash
# Your environment
export CLUSTER_NAME="your-cluster-name"
export AWS_REGION="us-east-1"  # your region
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export DOMAIN="example.com"  # your domain
export HOSTED_ZONE_ID="Z1234567890ABC"  # your Route 53 zone

# Verify
echo "Cluster: $CLUSTER_NAME"
echo "Region: $AWS_REGION"
echo "Account: $AWS_ACCOUNT_ID"
echo "Domain: $DOMAIN"
echo "Zone ID: $HOSTED_ZONE_ID"
```

---

## 4. Installation Steps

### 4.1 Installation Overview

We'll install:
1. Gateway API CRDs
2. AWS Gateway API Controller
3. cert-manager (for TLS certificates)
4. Configure Route 53 integration

### 4.2 Step 1: Install Gateway API CRDs

Gateway API CRDs must be installed first:

```bash
# Install Gateway API CRDs (v1.0.0 - stable)
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.0.0/standard-install.yaml

# Verify installation
kubectl get crd | grep gateway

# Expected output:
# gatewayclasses.gateway.networking.k8s.io
# gateways.gateway.networking.k8s.io
# httproutes.gateway.networking.k8s.io
# referencegrants.gateway.networking.k8s.io
# grpcroutes.gateway.networking.k8s.io  (if installed extended)

# Check versions
kubectl api-resources | grep gateway
```

**Verification:**

```bash
# Describe GatewayClass CRD
kubectl explain gatewayclass

# Describe Gateway CRD
kubectl explain gateway

# Describe HTTPRoute CRD
kubectl explain httproute
```

### 4.3 Step 2: Install AWS Load Balancer Controller

**Note:** AWS Gateway API Controller builds on AWS Load Balancer Controller.

**Create IAM Policy:**

```bash
# Download IAM policy
curl -o iam-policy.json https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/main/docs/install/iam_policy.json

# Create IAM policy
aws iam create-policy \
    --policy-name AWSLoadBalancerControllerIAMPolicy \
    --policy-document file://iam-policy.json

# Note the policy ARN
export LBC_POLICY_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:policy/AWSLoadBalancerControllerIAMPolicy"
```

**Create IAM Service Account:**

```bash
# Create service account with IAM role
eksctl create iamserviceaccount \
  --cluster=$CLUSTER_NAME \
  --namespace=kube-system \
  --name=aws-load-balancer-controller \
  --attach-policy-arn=$LBC_POLICY_ARN \
  --override-existing-serviceaccounts \
  --region $AWS_REGION \
  --approve

# Verify service account
kubectl get sa aws-load-balancer-controller -n kube-system
kubectl describe sa aws-load-balancer-controller -n kube-system
```

**Install Controller with Helm:**

```bash
# Add EKS Helm repository
helm repo add eks https://aws.github.io/eks-charts
helm repo update

# Install AWS Load Balancer Controller
helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  --set clusterName=$CLUSTER_NAME \
  --set serviceAccount.create=false \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set region=$AWS_REGION \
  --set vpcId=$(aws eks describe-cluster --name $CLUSTER_NAME --region $AWS_REGION --query "cluster.resourcesVpcConfig.vpcId" --output text) \
  --set enableGatewayAPI=true

# Verify installation
kubectl get deployment -n kube-system aws-load-balancer-controller
kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller

# Check logs
kubectl logs -n kube-system deployment/aws-load-balancer-controller
```

**Expected output:**

```
NAME                                            READY   STATUS    RESTARTS   AGE
aws-load-balancer-controller-xxxxxxxxxx-xxxxx   1/1     Running   0          2m
```

### 4.4 Step 3: Install cert-manager

cert-manager automates TLS certificate management:

```bash
# Install cert-manager
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.13.2/cert-manager.yaml

# Wait for cert-manager to be ready
kubectl wait --for=condition=Available --timeout=300s \
  deployment/cert-manager -n cert-manager

kubectl wait --for=condition=Available --timeout=300s \
  deployment/cert-manager-webhook -n cert-manager

kubectl wait --for=condition=Available --timeout=300s \
  deployment/cert-manager-cainjector -n cert-manager

# Verify installation
kubectl get pods -n cert-manager

# Expected output:
# NAME                                      READY   STATUS    RESTARTS   AGE
# cert-manager-xxxxxxxxxx-xxxxx             1/1     Running   0          2m
# cert-manager-cainjector-xxxxxxxxxx-xxxxx  1/1     Running   0          2m
# cert-manager-webhook-xxxxxxxxxx-xxxxx     1/1     Running   0          2m
```

### 4.5 Step 4: Configure Route 53 for cert-manager

For DNS-01 challenges (wildcard certificates):

```bash
# Create IAM policy for Route 53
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
      "Resource": "arn:aws:route53:::hostedzone/${HOSTED_ZONE_ID}"
    },
    {
      "Effect": "Allow",
      "Action": "route53:ListHostedZonesByName",
      "Resource": "*"
    }
  ]
}
EOF

# Create IAM policy
aws iam create-policy \
    --policy-name CertManagerRoute53Policy \
    --policy-document file://route53-policy.json

export ROUTE53_POLICY_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:policy/CertManagerRoute53Policy"

# Create service account for cert-manager
eksctl create iamserviceaccount \
  --cluster=$CLUSTER_NAME \
  --namespace=cert-manager \
  --name=cert-manager \
  --attach-policy-arn=$ROUTE53_POLICY_ARN \
  --override-existing-serviceaccounts \
  --region $AWS_REGION \
  --approve

# Verify
kubectl get sa cert-manager -n cert-manager
kubectl describe sa cert-manager -n cert-manager
```

### 4.6 Step 5: Create GatewayClass

```bash
# Create GatewayClass for AWS
kubectl apply -f - <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: aws-alb
spec:
  controllerName: gateway.networking.k8s.io/aws-alb-controller
  description: "AWS Application Load Balancer"
EOF

# Verify
kubectl get gatewayclass
kubectl describe gatewayclass aws-alb
```

**Expected output:**

```
NAME      CONTROLLER                                       ACCEPTED   AGE
aws-alb   gateway.networking.k8s.io/aws-alb-controller     True       10s
```

---

## 5. Verification

### 5.1 Verification Checklist

```bash
# 1. Gateway API CRDs
echo "=== Gateway API CRDs ==="
kubectl get crd | grep gateway

# 2. AWS Load Balancer Controller
echo "=== AWS Load Balancer Controller ==="
kubectl get deployment -n kube-system aws-load-balancer-controller
kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller

# 3. cert-manager
echo "=== cert-manager ==="
kubectl get pods -n cert-manager

# 4. GatewayClass
echo "=== GatewayClass ==="
kubectl get gatewayclass
kubectl describe gatewayclass aws-alb

# 5. IAM Service Accounts
echo "=== IAM Service Accounts ==="
kubectl get sa aws-load-balancer-controller -n kube-system
kubectl get sa cert-manager -n cert-manager

# 6. Check controller logs for errors
echo "=== Controller Logs (last 20 lines) ==="
kubectl logs -n kube-system deployment/aws-load-balancer-controller --tail=20
```

### 5.2 Test Installation

Create a test Gateway:

```bash
kubectl apply -f - <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: test-gateway
  namespace: default
spec:
  gatewayClassName: aws-alb
  listeners:
  - name: http
    protocol: HTTP
    port: 80
EOF

# Watch Gateway status
kubectl get gateway test-gateway -w

# After a few minutes, check status
kubectl describe gateway test-gateway

# Clean up test
kubectl delete gateway test-gateway
```

---

## 6. Troubleshooting

### 6.1 Common Issues

**Issue 1: Gateway API CRDs not found**

```bash
# Symptom
Error from server (NotFound): error when creating "gateway.yaml": the server could not find the requested resource

# Solution
kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.0.0/standard-install.yaml

# Verify
kubectl get crd | grep gateway
```

**Issue 2: AWS Load Balancer Controller not starting**

```bash
# Check logs
kubectl logs -n kube-system deployment/aws-load-balancer-controller

# Common causes:
# - IAM permissions missing
# - Service account not configured correctly
# - VPC ID incorrect

# Verify IAM role
kubectl describe sa aws-load-balancer-controller -n kube-system

# Should show: eks.amazonaws.com/role-arn annotation
```

**Issue 3: GatewayClass not Accepted**

```bash
# Check status
kubectl describe gatewayclass aws-alb

# Common causes:
# - Controller not running
# - controllerName mismatch
# - Gateway API CRDs version mismatch

# Verify controller name
kubectl logs -n kube-system deployment/aws-load-balancer-controller | grep gateway
```

**Issue 4: cert-manager webhook not ready**

```bash
# Check webhook
kubectl get validatingwebhookconfigurations
kubectl get mutatingwebhookconfigurations

# Check cert-manager webhook logs
kubectl logs -n cert-manager deployment/cert-manager-webhook

# If webhook failing, check network policies and security groups
```

### 6.2 Useful Commands

```bash
# Check all Gateway API resources
kubectl get gatewayclass,gateway,httproute --all-namespaces

# Check events
kubectl get events --all-namespaces --sort-by='.lastTimestamp'

# Check controller logs
kubectl logs -n kube-system deployment/aws-load-balancer-controller -f

# Check AWS load balancers
aws elbv2 describe-load-balancers --region $AWS_REGION

# Check AWS target groups
aws elbv2 describe-target-groups --region $AWS_REGION
```

---

## 📝 Lab Exercises

- **Lab 3.1:** Installation Verification
- **Lab 3.2:** Troubleshooting Common Issues
- **Lab 3.3:** Monitoring and Observability Setup

(See `labs/` directory)

---

## 🎯 Key Takeaways

1. **AWS Gateway API Controller recommended for EKS**
   - Native AWS integration
   - Smooth migration from ALB Ingress Controller

2. **Installation order matters**
   - Gateway API CRDs first
   - Then controller
   - Then cert-manager

3. **IAM permissions are critical**
   - Service accounts need proper IAM roles
   - Test permissions thoroughly

4. **GatewayClass connects API to implementation**
   - Must be accepted by controller
   - References controllerName

5. **cert-manager enables automated TLS**
   - Required for Let's Encrypt integration
   - Route 53 DNS-01 for wildcard certs

---

**Next Module:** [Module 04: First End-to-End Implementation](../module-04-first-implementation/README.md)
