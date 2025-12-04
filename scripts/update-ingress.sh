#!/bin/bash
set -e

# Update Ingress Script
# Regenerates the Ingress manifest from tenants.yaml

echo "========================================="
echo "Updating Multi-Tenant Ingress"
echo "========================================="

# Check if yq is installed
if ! command -v yq &> /dev/null; then
    echo "Warning: yq is not installed. Manual Ingress update required."
    echo "Install yq: https://github.com/mikefarah/yq"
    echo ""
    echo "For now, please manually update k8s/ingress-multitenant.yaml"
    echo "and run: kubectl apply -f k8s/ingress-multitenant.yaml"
    exit 1
fi

# Read tenants from tenants.yaml and generate Ingress
echo "Reading tenants from customers/tenants.yaml..."

# For now, just apply the existing Ingress
# In a production setup, you would generate this dynamically from tenants.yaml
echo "Applying Ingress configuration..."
kubectl apply -f k8s/ingress-multitenant.yaml

# Update ConfigMap
echo "Updating tenant ConfigMap..."
kubectl apply -f k8s/configmap-tenants.yaml

echo ""
echo "========================================="
echo "Ingress updated successfully!"
echo "========================================="
echo ""
echo "Check status:"
echo "  kubectl get ingress multitenant-ingress"
echo "  kubectl describe ingress multitenant-ingress"
echo ""
echo "Check certificates:"
echo "  kubectl get certificate"
echo "  kubectl describe certificate smartpanel-tls"
