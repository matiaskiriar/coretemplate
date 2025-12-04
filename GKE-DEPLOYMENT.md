# GKE Multi-Tenant Deployment Guide

> 📊 **See the interactive architecture diagram**: [ARCHITECTURE.md](file:///home/matias/Documentos/services/Proyectos/coretemplate/ARCHITECTURE.md)

## Architecture Overview

### Updated Architecture with Google Cloud Storage + CDN

```
┌─────────────────────────────────────────────────────────────────────┐
│                         INTERNET / USERS                             │
│  mostor.smartpanel.ar | morelli.smartpanel.ar | cliente1.grido...   │
└────────────┬────────────────────────────────────┬────────────────────┘
             │                                    │
             │ Web Traffic                        │ File Access
             ▼                                    ▼
┌────────────────────────────┐      ┌─────────────────────────────────┐
│  Google Cloud Load Balancer│      │      Cloud CDN (Global)         │
│  + NGINX Ingress Controller│      │   ┌─────────────────────────┐   │
│  + cert-manager/Let's Encrypt     │   │ Google Cloud Storage    │   │
└────────────┬───────────────┘      │   │ gs://coretemplate-files │   │
             │                      │   │ ├─ public/  (images)    │   │
             ▼                      │   │ └─ private/ (docs/PDFs) │   │
┌────────────────────────────────────┐  └─────────────────────────┘   │
│      GKE CLUSTER (Multi-Tenant)    │◄──────────────────────────────┘
│  ┌──────────────────────────────┐  │
│  │ Frontend (Blue) - Auto-Scale │  │
│  │ • Smartpanel (2-10 pods)     │  │
│  │ • Pida-web (2-10 pods)       │  │
│  └──────────────────────────────┘  │
│  ┌──────────────────────────────┐  │
│  │ Backend (Green) - Auto-Scale │  │
│  │ • Parse Server (2-10 pods)   │  │
│  │ • API Services (2-8 pods)    │  │
│  │ • Microservicio ◄────────────┼──┐ Upload/Download
│  └──────────────────────────────┘  │ │ to GCS
│  ┌──────────────────────────────┐  │ │
│  │ Data Layer (Orange)          │  │ │
│  │ • MySQL (100Gi PV)           │  │ │
│  │ • MongoDB (100Gi PV)         │  │ │
│  └──────────────────────────────┘  │ │
│  ┌──────────────────────────────┐  │ │
│  │ Config: Tenant Mapping       │  │ │
│  │ Secrets: DB, GCS, Registry   │  │ │
│  └──────────────────────────────┘  │ │
└────────────────────────────────────┘ │
                                       │
                                       ▼
                        ┌──────────────────────────┐
                        │ Google Cloud Storage     │
                        │ • Images (PNG, JPG)      │
                        │ • Documents (PDF)        │
                        │ • Data exports (CSV)     │
                        │ • $0.02/GB/month         │
                        │ • Unlimited scalability  │
                        └──────────────────────────┘
```

### Key Components:
- 🌐 **Multi-Tenant Domains** - All customers share infrastructure
- ⚡ **Load Balancer & Ingress** - Routes web traffic with SSL
- 📦 **Cloud Storage + CDN** - Serves files globally with caching
- 🔵 **Frontend Services** - Auto-scales 2-10 replicas
- 🟢 **Backend Services** - Auto-scales 2-10 replicas
- 🟠 **Databases** - MySQL & MongoDB with persistent storage
- 🔐 **Tenant Isolation** - Data separated by tenant ID

### Data Flow:
1. **Web Requests**: Users → Load Balancer → Ingress → Services → Databases
2. **File Access**: Users → CDN → Cloud Storage (cached, fast)
3. **File Upload**: App → Microservicio → Cloud Storage





## Prerequisites

1. **GCP Account** with billing enabled
2. **gcloud CLI** installed and configured
3. **kubectl** installed
4. **Helm** installed (v3+)
5. **Domain names** configured (e.g., *.smartpanel.ar, *.marketplace.ar)

## Step 1: Set Up GCP Project

```bash
# Set your project ID
export GCP_PROJECT_ID="your-project-id"
export GCP_REGION="us-central1"
export GCP_ZONE="us-central1-a"

# Authenticate
gcloud auth login
gcloud config set project $GCP_PROJECT_ID
```

## Step 2: Create GKE Cluster

```bash
# Run the cluster setup script
cd gke
./cluster-setup.sh

# This will:
# - Enable required APIs
# - Create a GKE cluster with autoscaling (3-10 nodes)
# - Configure kubectl context
```

**Expected time**: 5-10 minutes

## Step 3: Install NGINX Ingress Controller

```bash
# Install NGINX Ingress
./install-ingress-nginx.sh

# Wait for external IP assignment
kubectl get svc -n ingress-nginx ingress-nginx-controller --watch

# Note the EXTERNAL-IP for DNS configuration
```

**Expected time**: 3-5 minutes

## Step 4: Install cert-manager

```bash
# Install cert-manager for SSL
./install-cert-manager.sh

# Verify installation
kubectl get pods -n cert-manager
kubectl get clusterissuer
```

**Expected time**: 2-3 minutes

## Step 5: Configure DNS

Point your domains to the Ingress external IP:

```
# Option 1: Wildcard DNS (recommended)
*.smartpanel.ar      A    <EXTERNAL-IP>
*.marketplace.ar     A    <EXTERNAL-IP>

# Option 2: Individual records
mostor.smartpanel.ar        A    <EXTERNAL-IP>
morelli.smartpanel.ar       A    <EXTERNAL-IP>
cliente1.grido.smartpanel.ar A   <EXTERNAL-IP>
# ... etc
```

## Step 6: Create GitLab Registry Secret

```bash
# Create secret for pulling private images
kubectl create secret docker-registry gitlab-registry \
  --docker-server=registry.gitlab.com \
  --docker-username=<your-username> \
  --docker-password=<your-token> \
  --docker-email=<your-email>
```

## Step 7: Deploy Application

```bash
cd ..

# 1. Deploy secrets
kubectl apply -f k8s/secrets.yaml

# 2. Deploy databases
kubectl apply -f k8s/mysql-deployment.yaml
kubectl apply -f k8s/mongo-deployment.yaml

# Wait for databases to be ready
kubectl wait --for=condition=ready pod -l app=mysql --timeout=300s
kubectl wait --for=condition=ready pod -l app=mongo --timeout=300s

# 3. Deploy backend services
kubectl apply -f k8s/parse-deployment.yaml
kubectl apply -f k8s/dashboard-deployment.yaml
kubectl apply -f k8s/api-sql-apps-deployment.yaml
kubectl apply -f k8s/api-deployment.yaml
kubectl apply -f k8s/microservicio-deployment.yaml
kubectl apply -f k8s/ds-deployment.yaml
kubectl apply -f k8s/phpmyadmin-deployment.yaml

# 4. Deploy frontend services
kubectl apply -f k8s/smartpanel-deployment.yaml
kubectl apply -f k8s/pida-web-deployment.yaml

# 5. Deploy tenant configuration
kubectl apply -f k8s/configmap-tenants.yaml

# 6. Deploy multi-tenant Ingress
kubectl apply -f k8s/ingress-multitenant.yaml

# 7. Deploy HPA (Horizontal Pod Autoscalers)
kubectl apply -f k8s/hpa/
```

## Step 8: Verify Deployment

```bash
# Check all pods are running
kubectl get pods

# Check Ingress
kubectl get ingress multitenant-ingress

# Check SSL certificates
kubectl get certificate

# Check HPA status
kubectl get hpa
```

## Step 9: Wait for SSL Certificates

```bash
# Monitor certificate issuance
kubectl get certificate --watch

# Check certificate details
kubectl describe certificate smartpanel-tls
kubectl describe certificate marketplace-tls
```

SSL certificates can take 5-15 minutes to be issued.

## Step 10: Test Access

Once DNS propagates and certificates are issued:

```bash
# Test each customer domain
curl -I https://mostor.smartpanel.ar
curl -I https://morelli.smartpanel.ar
curl -I https://cliente1.grido.smartpanel.ar
```

## Adding New Tenants

```bash
# Use the add-tenant script
./scripts/add-tenant.sh nuevo-cliente "Nuevo Cliente" nuevo.smartpanel.ar nuevo.marketplace.ar

# Then update DNS and wait for SSL certificate
```

## Monitoring

```bash
# View logs
kubectl logs -f deployment/parse
kubectl logs -f deployment/smartpanel

# Check resource usage
kubectl top nodes
kubectl top pods

# Check HPA status
kubectl get hpa
```

## Scaling

The application will auto-scale based on CPU/memory usage. You can also manually scale:

```bash
# Manual scaling (if needed)
kubectl scale deployment parse --replicas=5

# Check HPA scaling events
kubectl describe hpa parse-hpa
```

## Troubleshooting

### Pods not starting
```bash
kubectl describe pod <pod-name>
kubectl logs <pod-name>
```

### SSL certificate not issuing
```bash
kubectl describe certificate smartpanel-tls
kubectl describe certificaterequest
kubectl logs -n cert-manager deployment/cert-manager
```

### Ingress not routing correctly
```bash
kubectl describe ingress multitenant-ingress
kubectl logs -n ingress-nginx deployment/ingress-nginx-controller
```

### Database connection issues
```bash
# Check database pods
kubectl get pods -l app=mysql
kubectl get pods -l app=mongo

# Check logs
kubectl logs deployment/mysql
kubectl logs deployment/mongo
```

## Backup Strategy

### Database Backups

For production, consider using managed databases:
- **Cloud SQL** for MySQL
- **MongoDB Atlas** for MongoDB

Or implement backup CronJobs:

```bash
# Example MySQL backup CronJob
kubectl apply -f k8s/backup/mysql-backup-cronjob.yaml
```

## Cost Optimization

1. **Right-size resources**: Monitor actual usage and adjust resource requests/limits
2. **Use Preemptible nodes**: For non-critical workloads
3. **Enable cluster autoscaling**: Already configured
4. **Use committed use discounts**: For predictable workloads

## Security Checklist

- [ ] Enable network policies
- [ ] Use Google Secret Manager for sensitive data
- [ ] Enable Pod Security Policies
- [ ] Regular security updates
- [ ] Monitor with Cloud Security Command Center
- [ ] Implement rate limiting
- [ ] Regular backup testing

## Next Steps

1. Set up monitoring with Prometheus/Grafana
2. Configure alerting
3. Implement CI/CD pipeline
4. Set up staging environment
5. Plan database migration strategy
6. Implement tenant data initialization
