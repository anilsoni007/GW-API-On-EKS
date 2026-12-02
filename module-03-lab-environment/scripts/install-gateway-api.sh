#!/bin/bash

# Kubernetes Gateway API Installation Script for AWS EKS
# This script automates the installation of Gateway API components
# 
# Prerequisites:
# - AWS EKS cluster running
# - kubectl configured
# - AWS CLI configured
# - eksctl installed
# - Helm installed

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Functions
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check kubectl
    if ! command -v kubectl &> /dev/null; then
        log_error "kubectl not found. Please install kubectl."
        exit 1
    fi
    log_info "✓ kubectl found: $(kubectl version --client --short 2>/dev/null || kubectl version --client)"
    
    # Check AWS CLI
    if ! command -v aws &> /dev/null; then
        log_error "aws CLI not found. Please install AWS CLI."
        exit 1
    fi
    log_info "✓ AWS CLI found: $(aws --version)"
    
    # Check eksctl
    if ! command -v eksctl &> /dev/null; then
        log_error "eksctl not found. Please install eksctl."
        exit 1
    fi
    log_info "✓ eksctl found: $(eksctl version)"
    
    # Check Helm
    if ! command -v helm &> /dev/null; then
        log_error "helm not found. Please install Helm."
        exit 1
    fi
    log_info "✓ Helm found: $(helm version --short)"
    
    # Check cluster access
    if ! kubectl cluster-info &> /dev/null; then
        log_error "Cannot access Kubernetes cluster. Please configure kubectl."
        exit 1
    fi
    log_info "✓ Cluster access verified"
}

set_environment() {
    log_info "Setting up environment variables..."
    
    # Prompt for cluster name if not set
    if [ -z "$CLUSTER_NAME" ]; then
        read -p "Enter your EKS cluster name: " CLUSTER_NAME
    fi
    
    # Get AWS region from cluster
    if [ -z "$AWS_REGION" ]; then
        AWS_REGION=$(aws eks describe-cluster --name "$CLUSTER_NAME" --query 'cluster.arn' --output text | cut -d: -f4)
    fi
    
    # Get AWS account ID
    AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    
    # Get VPC ID
    VPC_ID=$(aws eks describe-cluster --name "$CLUSTER_NAME" --region "$AWS_REGION" --query "cluster.resourcesVpcConfig.vpcId" --output text)
    
    log_info "Cluster Name: $CLUSTER_NAME"
    log_info "AWS Region: $AWS_REGION"
    log_info "AWS Account: $AWS_ACCOUNT_ID"
    log_info "VPC ID: $VPC_ID"
    
    echo ""
    read -p "Continue with these settings? (y/n) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_error "Installation cancelled"
        exit 1
    fi
}

install_gateway_api_crds() {
    log_info "Installing Gateway API CRDs..."
    
    kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.0.0/standard-install.yaml
    
    # Wait for CRDs to be established
    log_info "Waiting for CRDs to be established..."
    sleep 5
    
    # Verify
    log_info "Verifying Gateway API CRDs..."
    kubectl get crd | grep gateway
    
    log_info "✓ Gateway API CRDs installed"
}

create_lb_controller_iam() {
    log_info "Creating IAM policy for AWS Load Balancer Controller..."
    
    # Download IAM policy
    curl -s -o /tmp/iam-policy.json https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/main/docs/install/iam_policy.json
    
    # Check if policy already exists
    POLICY_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:policy/AWSLoadBalancerControllerIAMPolicy"
    if aws iam get-policy --policy-arn "$POLICY_ARN" &> /dev/null; then
        log_warn "IAM policy already exists: $POLICY_ARN"
    else
        log_info "Creating IAM policy..."
        aws iam create-policy \
            --policy-name AWSLoadBalancerControllerIAMPolicy \
            --policy-document file:///tmp/iam-policy.json
    fi
    
    log_info "Creating IAM service account..."
    eksctl create iamserviceaccount \
        --cluster="$CLUSTER_NAME" \
        --namespace=kube-system \
        --name=aws-load-balancer-controller \
        --attach-policy-arn="$POLICY_ARN" \
        --override-existing-serviceaccounts \
        --region "$AWS_REGION" \
        --approve || log_warn "Service account may already exist"
    
    log_info "✓ IAM setup complete"
}

install_lb_controller() {
    log_info "Installing AWS Load Balancer Controller..."
    
    # Add Helm repo
    helm repo add eks https://aws.github.io/eks-charts
    helm repo update
    
    # Install controller
    log_info "Installing controller with Helm..."
    helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
        -n kube-system \
        --set clusterName="$CLUSTER_NAME" \
        --set serviceAccount.create=false \
        --set serviceAccount.name=aws-load-balancer-controller \
        --set region="$AWS_REGION" \
        --set vpcId="$VPC_ID" \
        --set enableGatewayAPI=true \
        --wait || log_warn "Controller may already be installed"
    
    # Wait for deployment
    log_info "Waiting for controller to be ready..."
    kubectl wait --for=condition=Available --timeout=300s \
        deployment/aws-load-balancer-controller -n kube-system
    
    # Verify
    log_info "Verifying controller..."
    kubectl get deployment -n kube-system aws-load-balancer-controller
    kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller
    
    log_info "✓ AWS Load Balancer Controller installed"
}

install_cert_manager() {
    log_info "Installing cert-manager..."
    
    # Install cert-manager
    kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.13.2/cert-manager.yaml
    
    # Wait for cert-manager to be ready
    log_info "Waiting for cert-manager to be ready..."
    kubectl wait --for=condition=Available --timeout=300s \
        deployment/cert-manager -n cert-manager
    kubectl wait --for=condition=Available --timeout=300s \
        deployment/cert-manager-webhook -n cert-manager
    kubectl wait --for=condition=Available --timeout=300s \
        deployment/cert-manager-cainjector -n cert-manager
    
    # Verify
    log_info "Verifying cert-manager..."
    kubectl get pods -n cert-manager
    
    log_info "✓ cert-manager installed"
}

create_gatewayclass() {
    log_info "Creating GatewayClass..."
    
    kubectl apply -f - <<EOF
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: aws-alb
spec:
  controllerName: gateway.networking.k8s.io/aws-alb-controller
  description: "AWS Application Load Balancer"
EOF
    
    # Wait a bit for controller to process
    sleep 5
    
    # Verify
    log_info "Verifying GatewayClass..."
    kubectl get gatewayclass aws-alb
    kubectl describe gatewayclass aws-alb
    
    log_info "✓ GatewayClass created"
}

verify_installation() {
    log_info "Verifying complete installation..."
    
    echo ""
    log_info "=== Gateway API CRDs ==="
    kubectl get crd | grep gateway
    
    echo ""
    log_info "=== AWS Load Balancer Controller ==="
    kubectl get deployment -n kube-system aws-load-balancer-controller
    
    echo ""
    log_info "=== cert-manager ==="
    kubectl get pods -n cert-manager
    
    echo ""
    log_info "=== GatewayClass ==="
    kubectl get gatewayclass
    
    echo ""
    log_info "=== Installation Summary ==="
    log_info "✓ Gateway API CRDs installed"
    log_info "✓ AWS Load Balancer Controller running"
    log_info "✓ cert-manager running"
    log_info "✓ GatewayClass 'aws-alb' created"
    
    echo ""
    log_info "Installation complete!"
    echo ""
    log_info "Next steps:"
    log_info "1. Configure Route 53 integration (see module-03-lab-environment/README.md)"
    log_info "2. Proceed to Module 04: First Implementation"
    log_info "3. Create your first Gateway and HTTPRoute"
}

# Main installation flow
main() {
    echo "========================================="
    echo "Gateway API Installation for AWS EKS"
    echo "========================================="
    echo ""
    
    check_prerequisites
    set_environment
    
    echo ""
    log_info "Starting installation..."
    echo ""
    
    install_gateway_api_crds
    echo ""
    
    create_lb_controller_iam
    echo ""
    
    install_lb_controller
    echo ""
    
    install_cert_manager
    echo ""
    
    create_gatewayclass
    echo ""
    
    verify_installation
}

# Run main function
main
