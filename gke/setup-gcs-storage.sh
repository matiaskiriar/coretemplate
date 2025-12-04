#!/bin/bash
set -e

# Google Cloud Storage Setup Script
# Creates GCS bucket with CDN for multi-tenant file storage

# Configuration
PROJECT_ID="${GCP_PROJECT_ID:-your-project-id}"
BUCKET_NAME="${GCS_BUCKET_NAME:-coretemplate-files}"
REGION="${GCS_REGION:-us}"
BACKEND_BUCKET_NAME="${BUCKET_NAME}-cdn-backend"

echo "========================================="
echo "Google Cloud Storage + CDN Setup"
echo "========================================="
echo "Project ID: $PROJECT_ID"
echo "Bucket Name: $BUCKET_NAME"
echo "Region: $REGION"
echo "========================================="

# Set the project
gcloud config set project "$PROJECT_ID"

# Enable required APIs
echo "Enabling required APIs..."
gcloud services enable storage-api.googleapis.com
gcloud services enable compute.googleapis.com

# Create GCS bucket
echo "Creating GCS bucket..."
gsutil mb -c STANDARD -l $REGION gs://$BUCKET_NAME

# Enable uniform bucket-level access
echo "Enabling uniform bucket-level access..."
gsutil uniformbucketlevelaccess set on gs://$BUCKET_NAME

# Set lifecycle policy (optional - delete files older than 365 days in temp folder)
echo "Setting lifecycle policy..."
cat > lifecycle.json <<EOF
{
  "lifecycle": {
    "rule": [
      {
        "action": {"type": "Delete"},
        "condition": {
          "age": 365,
          "matchesPrefix": ["temp/"]
        }
      }
    ]
  }
}
EOF
gsutil lifecycle set lifecycle.json gs://$BUCKET_NAME
rm lifecycle.json

# Set CORS policy for web access
echo "Setting CORS policy..."
cat > cors.json <<EOF
[
  {
    "origin": ["*"],
    "method": ["GET", "HEAD", "PUT", "POST", "DELETE"],
    "responseHeader": ["Content-Type", "Access-Control-Allow-Origin"],
    "maxAgeSeconds": 3600
  }
]
EOF
gsutil cors set cors.json gs://$BUCKET_NAME
rm cors.json

# Create folder structure
echo "Creating folder structure..."
echo "Creating tenant folders..."
for tenant in mostor morelli grido-cliente1 grido-cliente2; do
  echo "  - $tenant/"
  gsutil -m cp /dev/null gs://$BUCKET_NAME/public/$tenant/.keep
  gsutil -m cp /dev/null gs://$BUCKET_NAME/private/$tenant/.keep
done

# Set public access for public folder
echo "Setting public access for public folder..."
gsutil iam ch allUsers:objectViewer gs://$BUCKET_NAME/public

# Create service account for application access
echo "Creating service account..."
SA_NAME="gcs-storage-access"
SA_EMAIL="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

gcloud iam service-accounts create $SA_NAME \
  --display-name="GCS Storage Access for Applications" \
  --description="Service account for GKE pods to access GCS" || echo "Service account already exists"

# Grant permissions to service account
echo "Granting permissions..."
gsutil iam ch serviceAccount:${SA_EMAIL}:objectAdmin gs://$BUCKET_NAME

# Create key for service account
echo "Creating service account key..."
gcloud iam service-accounts keys create gcs-key.json \
  --iam-account=$SA_EMAIL

echo "Service account key saved to: gcs-key.json"

# Create Kubernetes secret with service account key
echo "Creating Kubernetes secret..."
kubectl create secret generic gcs-credentials \
  --from-file=key.json=gcs-key.json \
  --dry-run=client -o yaml > ../k8s/gcs-secret.yaml

echo "Kubernetes secret manifest created: k8s/gcs-secret.yaml"

# Set up Cloud CDN (requires load balancer backend)
echo ""
echo "========================================="
echo "Setting up Cloud CDN..."
echo "========================================="

# Create backend bucket for CDN
echo "Creating backend bucket..."
gcloud compute backend-buckets create $BACKEND_BUCKET_NAME \
  --gcs-bucket-name=$BUCKET_NAME \
  --enable-cdn \
  --cache-mode=CACHE_ALL_STATIC \
  --default-ttl=3600 \
  --max-ttl=86400 \
  --client-ttl=3600 || echo "Backend bucket already exists"

# Create URL map
echo "Creating URL map..."
gcloud compute url-maps create cdn-url-map \
  --default-backend-bucket=$BACKEND_BUCKET_NAME || echo "URL map already exists"

# Create SSL certificate (you'll need to add your domain)
echo ""
echo "To complete CDN setup with custom domain:"
echo "1. Create SSL certificate:"
echo "   gcloud compute ssl-certificates create cdn-cert --domains=cdn.yourdomain.com"
echo ""
echo "2. Create target HTTPS proxy:"
echo "   gcloud compute target-https-proxies create cdn-proxy --url-map=cdn-url-map --ssl-certificates=cdn-cert"
echo ""
echo "3. Create forwarding rule:"
echo "   gcloud compute forwarding-rules create cdn-forwarding-rule --global --target-https-proxy=cdn-proxy --ports=443"
echo ""
echo "4. Point your DNS (cdn.yourdomain.com) to the forwarding rule IP"

echo ""
echo "========================================="
echo "GCS + CDN Setup Complete!"
echo "========================================="
echo ""
echo "Bucket: gs://$BUCKET_NAME"
echo "Service Account: $SA_EMAIL"
echo "Secret file: gcs-key.json (keep this secure!)"
echo ""
echo "Folder structure:"
echo "  gs://$BUCKET_NAME/public/     - Public files (product images, etc.)"
echo "  gs://$BUCKET_NAME/private/    - Private files (invoices, reports)"
echo ""
echo "Public URL format:"
echo "  https://storage.googleapis.com/$BUCKET_NAME/public/{tenant-id}/file.jpg"
echo ""
echo "Next steps:"
echo "1. Apply the secret: kubectl apply -f k8s/gcs-secret.yaml"
echo "2. Update microservicio deployment to use GCS"
echo "3. Configure CDN domain (optional)"
echo "4. Test file upload/download"
