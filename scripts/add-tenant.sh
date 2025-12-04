#!/bin/bash
set -e

# Add Tenant Script
# Adds a new tenant to the multi-tenant system

# Check arguments
if [ "$#" -lt 3 ]; then
    echo "Usage: $0 <tenant-id> <tenant-name> <smartpanel-domain> [marketplace-domain]"
    echo "Example: $0 nuevo-cliente 'Nuevo Cliente' nuevo.smartpanel.ar nuevo.marketplace.ar"
    exit 1
fi

TENANT_ID="$1"
TENANT_NAME="$2"
SMARTPANEL_DOMAIN="$3"
MARKETPLACE_DOMAIN="${4:-}"

echo "========================================="
echo "Adding New Tenant"
echo "========================================="
echo "Tenant ID: $TENANT_ID"
echo "Tenant Name: $TENANT_NAME"
echo "Smartpanel Domain: $SMARTPANEL_DOMAIN"
echo "Marketplace Domain: $MARKETPLACE_DOMAIN"
echo "========================================="

# Add to tenants.yaml
echo "Adding tenant to customers/tenants.yaml..."
cat >> customers/tenants.yaml <<EOF

  - id: $TENANT_ID
    name: $TENANT_NAME
    domains:
      smartpanel: $SMARTPANEL_DOMAIN
EOF

if [ -n "$MARKETPLACE_DOMAIN" ]; then
    cat >> customers/tenants.yaml <<EOF
      marketplace: $MARKETPLACE_DOMAIN
EOF
fi

cat >> customers/tenants.yaml <<EOF
    status: active
    created: "$(date +%Y-%m-%d)"
EOF

echo "Tenant added to registry."

# Regenerate Ingress
echo "Updating Ingress configuration..."
./scripts/update-ingress.sh

# Update ConfigMap
echo "Updating tenant ConfigMap..."
kubectl create configmap tenant-config \
  --from-file=customers/tenants.yaml \
  --dry-run=client -o yaml | kubectl apply -f -

echo ""
echo "========================================="
echo "Tenant added successfully!"
echo "========================================="
echo ""
echo "Next steps:"
echo "1. Update DNS to point $SMARTPANEL_DOMAIN to your Ingress IP"
if [ -n "$MARKETPLACE_DOMAIN" ]; then
    echo "2. Update DNS to point $MARKETPLACE_DOMAIN to your Ingress IP"
fi
echo "3. Wait for SSL certificate to be issued (check with: kubectl get certificate)"
echo "4. Initialize tenant data in database (if needed)"
echo ""
echo "Verify:"
echo "  kubectl get ingress multitenant-ingress"
echo "  kubectl describe certificate smartpanel-tls"
