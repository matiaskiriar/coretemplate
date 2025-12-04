#!/bin/bash
set -e

# NGINX Ingress Controller Installation Script
# Installs NGINX Ingress Controller using Helm

echo "========================================="
echo "Installing NGINX Ingress Controller"
echo "========================================="

# Check if Helm is installed
if ! command -v helm &> /dev/null; then
    echo "Error: Helm is not installed. Please install Helm first."
    echo "Visit: https://helm.sh/docs/intro/install/"
    exit 1
fi

# Add NGINX Ingress Helm repository
echo "Adding NGINX Ingress Helm repository..."
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update

# Create namespace for ingress
echo "Creating ingress-nginx namespace..."
kubectl create namespace ingress-nginx --dry-run=client -o yaml | kubectl apply -f -

# Install NGINX Ingress Controller
echo "Installing NGINX Ingress Controller..."
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx \
  --set controller.replicaCount=2 \
  --set controller.nodeSelector."kubernetes\.io/os"=linux \
  --set controller.admissionWebhooks.patch.nodeSelector."kubernetes\.io/os"=linux \
  --set controller.service.type=LoadBalancer \
  --set controller.service.externalTrafficPolicy=Local \
  --set controller.metrics.enabled=true \
  --set controller.podAnnotations."prometheus\.io/scrape"="true" \
  --set controller.podAnnotations."prometheus\.io/port"="10254"

# Wait for LoadBalancer to get external IP
echo "Waiting for LoadBalancer to get external IP..."
echo "This may take a few minutes..."
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=300s

# Get the external IP
echo ""
echo "========================================="
echo "NGINX Ingress Controller installed!"
echo "========================================="
echo ""
echo "Getting LoadBalancer IP..."
EXTERNAL_IP=$(kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}')

if [ -z "$EXTERNAL_IP" ]; then
    echo "Warning: External IP not yet assigned. Run the following command to check:"
    echo "kubectl get svc -n ingress-nginx ingress-nginx-controller"
else
    echo "External IP: $EXTERNAL_IP"
    echo ""
    echo "Configure your DNS records to point to this IP:"
    echo "  *.smartpanel.ar     A    $EXTERNAL_IP"
    echo "  *.marketplace.ar    A    $EXTERNAL_IP"
fi

echo ""
echo "Next step: Run ./gke/install-cert-manager.sh"
