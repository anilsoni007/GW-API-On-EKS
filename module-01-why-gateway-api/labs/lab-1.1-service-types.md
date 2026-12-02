# Lab 1.1: Understanding Kubernetes Service Types

## 🎯 Objective

Deploy a simple application and expose it using ClusterIP, NodePort, and LoadBalancer services to understand the differences.

## 📋 Prerequisites

- EKS cluster running
- kubectl configured
- AWS CLI configured

## 🧪 Lab Steps

### Step 1: Create a Simple Application

Create a deployment with a simple HTTP server:

```yaml
# demo-app-deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: demo-app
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
        - containerPort: 80
          name: http
        resources:
          requests:
            memory: "64Mi"
            cpu: "100m"
          limits:
            memory: "128Mi"
            cpu: "200m"
```

**Deploy:**

```bash
kubectl apply -f demo-app-deployment.yaml
```

**Verify:**

```bash
# Check deployment
kubectl get deployments demo-app

# Check pods
kubectl get pods -l app=demo-app

# Check pod details
kubectl describe pod -l app=demo-app

# Get pod IPs
kubectl get pods -l app=demo-app -o wide
```

**Expected Output:**

```
NAME                        READY   STATUS    RESTARTS   AGE   IP            NODE
demo-app-7d9f8c8b6f-abc12   1/1     Running   0          30s   10.244.1.5    ip-10-0-1-100
demo-app-7d9f8c8b6f-def34   1/1     Running   0          30s   10.244.2.7    ip-10-0-2-200
demo-app-7d9f8c8b6f-ghi56   1/1     Running   0          30s   10.244.3.9    ip-10-0-3-150
```

**Note the Pod IPs** - these are internal to the cluster.

### Step 2: Test Direct Pod Access

Try accessing a pod directly (from within cluster):

```bash
# Get a pod IP
POD_IP=$(kubectl get pod -l app=demo-app -o jsonpath='{.items[0].status.podIP}')

echo "Pod IP: $POD_IP"

# Access from within cluster using a temporary pod
kubectl run test-pod --rm -it --image=curlimages/curl -- curl http://$POD_IP
```

**Expected Output:**

```html
Server address: 10.244.1.5:80
Server name: demo-app-7d9f8c8b6f-abc12
...
```

**Question:** What happens if the pod restarts? The IP changes!

### Step 3: Create ClusterIP Service

```yaml
# clusterip-service.yaml
apiVersion: v1
kind: Service
metadata:
  name: demo-app-clusterip
spec:
  type: ClusterIP  # This is the default type
  selector:
    app: demo-app
  ports:
  - protocol: TCP
    port: 80          # Service port
    targetPort: 80    # Container port
```

**Deploy:**

```bash
kubectl apply -f clusterip-service.yaml
```

**Verify:**

```bash
# Check service
kubectl get svc demo-app-clusterip

# Detailed info
kubectl describe svc demo-app-clusterip

# Check endpoints (should show all 3 pod IPs)
kubectl get endpoints demo-app-clusterip
```

**Expected Output:**

```
NAME                  TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)   AGE
demo-app-clusterip    ClusterIP   10.96.100.50    <none>        80/TCP    10s

Endpoints: 10.244.1.5:80,10.244.2.7:80,10.244.3.9:80
```

**Test from within cluster:**

```bash
# Get the ClusterIP
CLUSTER_IP=$(kubectl get svc demo-app-clusterip -o jsonpath='{.spec.clusterIP}')

echo "ClusterIP: $CLUSTER_IP"

# Test multiple times to see load balancing
kubectl run test-pod --rm -it --image=curlimages/curl -- sh -c "
  for i in 1 2 3 4 5; do
    echo 'Request $i:'
    curl -s http://$CLUSTER_IP | grep 'Server name'
    echo
  done
"
```

**Expected Output:**

```
Request 1:
Server name: demo-app-7d9f8c8b6f-abc12

Request 2:
Server name: demo-app-7d9f8c8b6f-def34

Request 3:
Server name: demo-app-7d9f8c8b6f-ghi56

Request 4:
Server name: demo-app-7d9f8c8b6f-abc12

Request 5:
Server name: demo-app-7d9f8c8b6f-def34
```

**Observation:** Requests are load balanced across pods!

**Try from outside cluster:**

```bash
# This will FAIL
curl http://$CLUSTER_IP
```

**Why it fails:** ClusterIP is only accessible from within the cluster.

### Step 4: Create NodePort Service

```yaml
# nodeport-service.yaml
apiVersion: v1
kind: Service
metadata:
  name: demo-app-nodeport
spec:
  type: NodePort
  selector:
    app: demo-app
  ports:
  - protocol: TCP
    port: 80
    targetPort: 80
    nodePort: 30080  # Optional: specify port (30000-32767)
```

**Deploy:**

```bash
kubectl apply -f nodeport-service.yaml
```

**Verify:**

```bash
# Check service
kubectl get svc demo-app-nodeport

# You should see NodePort assigned
```

**Expected Output:**

```
NAME                 TYPE       CLUSTER-IP      EXTERNAL-IP   PORT(S)        AGE
demo-app-nodeport    NodePort   10.96.200.75    <none>        80:30080/TCP   10s
```

**Understanding the output:**
- `80:30080/TCP` means:
  - Port 80: ClusterIP port
  - Port 30080: NodePort (open on all nodes)

**Get node information:**

```bash
# Get node external IPs (for EKS)
kubectl get nodes -o wide
```

**Test from outside (if nodes have public IPs):**

```bash
# Get a node external IP
NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="ExternalIP")].address}')

echo "Node IP: $NODE_IP"

# Access via NodePort
curl http://$NODE_IP:30080
```

**On EKS:** Nodes typically don't have public IPs by default. You'd need to:
1. Configure security groups to allow port 30080
2. Use bastion host or VPN
3. Or use LoadBalancer service (next step)

**How NodePort works:**

```bash
# Check iptables rules (on a node)
kubectl debug node/<node-name> -it --image=nicolaka/netshoot

# Inside the debug container
iptables -t nat -L -n | grep 30080
```

### Step 5: Create LoadBalancer Service

```yaml
# loadbalancer-service.yaml
apiVersion: v1
kind: Service
metadata:
  name: demo-app-loadbalancer
  annotations:
    # EKS-specific: use NLB instead of CLB
    service.beta.kubernetes.io/aws-load-balancer-type: "nlb"
spec:
  type: LoadBalancer
  selector:
    app: demo-app
  ports:
  - protocol: TCP
    port: 80
    targetPort: 80
```

**Deploy:**

```bash
kubectl apply -f loadbalancer-service.yaml
```

**Verify:**

```bash
# Check service (EXTERNAL-IP will be <pending> initially)
kubectl get svc demo-app-loadbalancer

# Watch until EXTERNAL-IP is assigned (takes 1-2 minutes)
kubectl get svc demo-app-loadbalancer -w
```

**Expected Output:**

```
NAME                     TYPE           CLUSTER-IP      EXTERNAL-IP                                      PORT(S)        AGE
demo-app-loadbalancer    LoadBalancer   10.96.150.100   a1b2c3d4e5f6-123456.elb.us-east-1.amazonaws.com   80:31234/TCP   2m
```

**Check AWS:**

```bash
# List load balancers
aws elbv2 describe-load-balancers --query 'LoadBalancers[*].[LoadBalancerName,DNSName,State.Code]' --output table
```

**Test from outside:**

```bash
# Get the load balancer hostname
LB_HOSTNAME=$(kubectl get svc demo-app-loadbalancer -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')

echo "Load Balancer: $LB_HOSTNAME"

# Wait for DNS propagation and LB to be active
sleep 30

# Test access
curl http://$LB_HOSTNAME

# Test load balancing
for i in {1..5}; do
  echo "Request $i:"
  curl -s http://$LB_HOSTNAME | grep "Server name"
done
```

**Expected Output:**

```
Request 1:
Server name: demo-app-7d9f8c8b6f-abc12

Request 2:
Server name: demo-app-7d9f8c8b6f-def34

Request 3:
Server name: demo-app-7d9f8c8b6f-ghi56
...
```

### Step 6: Compare All Three

```bash
# Get all services
kubectl get svc | grep demo-app

# Compare
echo "=== ClusterIP ==="
kubectl get svc demo-app-clusterip -o yaml | grep -A5 "type:"

echo "=== NodePort ==="
kubectl get svc demo-app-nodeport -o yaml | grep -A10 "type:"

echo "=== LoadBalancer ==="
kubectl get svc demo-app-loadbalancer -o yaml | grep -A15 "type:"
```

### Step 7: Understand the Cost

```bash
# Count load balancers (each LoadBalancer service creates one)
kubectl get svc --all-namespaces -o json | \
  jq '[.items[] | select(.spec.type=="LoadBalancer")] | length'

# Calculate monthly cost (AWS NLB example: ~$20/month)
NUM_LBS=$(kubectl get svc --all-namespaces -o json | jq '[.items[] | select(.spec.type=="LoadBalancer")] | length')

echo "Number of LoadBalancer services: $NUM_LBS"
echo "Estimated monthly cost (NLB): \$$(($NUM_LBS * 20))"
```

### Step 8: Test Failover

**Delete a pod and see services continue to work:**

```bash
# Get current pods
kubectl get pods -l app=demo-app

# Delete one pod
kubectl delete pod -l app=demo-app --field-selector=status.phase=Running | head -1

# Service continues to work
curl http://$LB_HOSTNAME

# New pod is created automatically
kubectl get pods -l app=demo-app
```

**Observation:** Services automatically update endpoints when pods change.

## 🔍 Verification

Answer these questions:

1. **What is the ClusterIP address range in your cluster?**
   ```bash
   kubectl cluster-info dump | grep -m 1 service-cluster-ip-range
   ```

2. **How many endpoints does each service have?**
   ```bash
   kubectl get endpoints | grep demo-app
   ```

3. **What happens if you scale the deployment to 5 replicas?**
   ```bash
   kubectl scale deployment demo-app --replicas=5
   kubectl get endpoints demo-app-clusterip
   ```

4. **Can you access ClusterIP from your laptop?**
   - Answer: No, only from within the cluster

5. **Can you access NodePort without configuring security groups?**
   - Answer: On EKS, no. You need to open the port in the node security group.

6. **How long does it take for AWS to provision a LoadBalancer?**
   - Measure it:
   ```bash
   kubectl get svc demo-app-loadbalancer -w
   ```

## 🧹 Cleanup

```bash
# Delete services
kubectl delete svc demo-app-clusterip demo-app-nodeport demo-app-loadbalancer

# Verify LB is deleted in AWS (takes a few minutes)
aws elbv2 describe-load-balancers

# Delete deployment
kubectl delete deployment demo-app
```

## 📊 Comparison Table

| Feature | ClusterIP | NodePort | LoadBalancer |
|---------|-----------|----------|--------------|
| **Accessibility** | Cluster only | Node IP:Port | External hostname/IP |
| **External IP** | No | No | Yes |
| **Port Range** | Any | 30000-32767 | Any |
| **Cloud LB** | No | No | Yes |
| **Cost** | Free | Free | ~$20/month per service |
| **Use Case** | Internal services | Development/testing | Production external |
| **Multiple services** | ✅ Unlimited | ❌ One per port | ❌ One LB each |

## 🎯 Key Takeaways

1. **ClusterIP** provides stable internal access with load balancing
2. **NodePort** exposes on all nodes but limited port range
3. **LoadBalancer** provisions cloud LB but costs add up quickly
4. Services automatically manage endpoints as pods change
5. For multiple applications, one LoadBalancer per service is expensive!

**This is why we need Ingress and Gateway API!**

---

**Next Lab:** [Lab 1.2 - Deploy NGINX Ingress Controller](lab-1.2-nginx-ingress.md)
