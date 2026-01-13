#!/bin/bash
set -e

# GKE Autopilot Setup Script
# This script creates a production-ready GKE Autopilot cluster
# Google manages the nodes, security, and scaling automatically.

# Configuration
PROJECT_ID="${GCP_PROJECT_ID:-your-project-id}"
CLUSTER_NAME="${CLUSTER_NAME:-coretemplate-autopilot}"
REGION="${GCP_REGION:-us-central1}"
NETWORK="${GCP_NETWORK:-default}"
SUBNETWORK="${GCP_SUBNETWORK:-default}"

echo "========================================="
echo "GKE Autopilot Setup"
echo "========================================="
echo "Project ID: $PROJECT_ID"
echo "Cluster Name: $CLUSTER_NAME"
echo "Region: $REGION"
echo "Mode: AUTOPILOT (Managed)"
echo "========================================="

# Set the project
echo "Setting GCP project..."
gcloud config set project "$PROJECT_ID"

# Enable required APIs
echo "Enabling required GCP APIs..."
gcloud services enable container.googleapis.com
gcloud services enable compute.googleapis.com
gcloud services enable dns.googleapis.com

# Create GKE Autopilot cluster
echo "Creating GKE Autopilot cluster..."
# Note: Autopilot clusters are Regional by default
gcloud container clusters create-auto "$CLUSTER_NAME" \
  --region "$REGION" \
  --network "$NETWORK" \
  --subnetwork "$SUBNETWORK" \
  --enable-private-nodes \
  --master-ipv4-cidr "172.16.0.0/28"

# Get cluster credentials
echo "Getting cluster credentials..."
gcloud container clusters get-credentials "$CLUSTER_NAME" --region "$REGION"

# Verify cluster
echo "Verifying cluster..."
kubectl cluster-info
kubectl get nodes

echo "========================================="
echo "GKE Autopilot Cluster created successfully!"
echo "========================================="
echo "Cluster Name: $CLUSTER_NAME"
echo "Region: $REGION"
echo ""
echo "Important Notes for Autopilot:"
echo "1. Resources (cpu/memory) are MANDATORY in your YAML files."
echo "2. We have updated your deployment files in k8s/ to include them."
echo "3. Privileged containers are restricted by default."
echo ""
echo "Next steps:"
echo "1. Run ./gke/install-ingress-nginx.sh"
echo "2. Run ./gke/install-cert-manager.sh"
echo "3. Deploy your applications (kubectl apply -f k8s/...)"
