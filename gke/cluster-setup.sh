#!/bin/bash
set -e

# GKE Cluster Setup Script
# This script creates a production-ready GKE cluster for multi-tenant deployment

# Configuration
PROJECT_ID="${GCP_PROJECT_ID:-your-project-id}"
CLUSTER_NAME="${CLUSTER_NAME:-coretemplate-prod}"
REGION="${GCP_REGION:-us-central1}"
ZONE="${GCP_ZONE:-us-central1-a}"
MACHINE_TYPE="${MACHINE_TYPE:-n1-standard-4}"
MIN_NODES="${MIN_NODES:-3}"
MAX_NODES="${MAX_NODES:-10}"
DISK_SIZE="${DISK_SIZE:-100}"

echo "========================================="
echo "GKE Cluster Setup"
echo "========================================="
echo "Project ID: $PROJECT_ID"
echo "Cluster Name: $CLUSTER_NAME"
echo "Region: $REGION"
echo "Machine Type: $MACHINE_TYPE"
echo "Nodes: $MIN_NODES - $MAX_NODES"
echo "========================================="

# Set the project
echo "Setting GCP project..."
gcloud config set project "$PROJECT_ID"

# Enable required APIs
echo "Enabling required GCP APIs..."
gcloud services enable container.googleapis.com
gcloud services enable compute.googleapis.com
gcloud services enable dns.googleapis.com

# Create GKE cluster
echo "Creating GKE cluster..."
gcloud container clusters create "$CLUSTER_NAME" \
  --zone "$ZONE" \
  --machine-type "$MACHINE_TYPE" \
  --disk-size "$DISK_SIZE" \
  --num-nodes "$MIN_NODES" \
  --enable-autoscaling \
  --min-nodes "$MIN_NODES" \
  --max-nodes "$MAX_NODES" \
  --enable-autorepair \
  --enable-autoupgrade \
  --enable-ip-alias \
  --network "default" \
  --subnetwork "default" \
  --enable-stackdriver-kubernetes \
  --addons HorizontalPodAutoscaling,HttpLoadBalancing \
  --workload-pool="$PROJECT_ID.svc.id.goog" \
  --enable-shielded-nodes \
  --shielded-secure-boot \
  --shielded-integrity-monitoring

# Get cluster credentials
echo "Getting cluster credentials..."
gcloud container clusters get-credentials "$CLUSTER_NAME" --zone "$ZONE"

# Verify cluster
echo "Verifying cluster..."
kubectl cluster-info
kubectl get nodes

echo "========================================="
echo "GKE Cluster created successfully!"
echo "========================================="
echo "Cluster Name: $CLUSTER_NAME"
echo "Zone: $ZONE"
echo ""
echo "Next steps:"
echo "1. Run ./gke/install-ingress-nginx.sh"
echo "2. Run ./gke/install-cert-manager.sh"
echo "3. Deploy your applications"
