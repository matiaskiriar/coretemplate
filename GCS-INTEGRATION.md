# Google Cloud Storage Integration Guide

## Overview

This guide explains how to use Google Cloud Storage (GCS) with Cloud CDN for storing and serving files (images, PDFs, CSVs) in the multi-tenant application.

## Architecture

```
User Upload → API → Microservicio → GCS
User Access → CDN → GCS (cached) → File
```

## Setup

### 1. Run GCS Setup Script

```bash
cd gke
export GCP_PROJECT_ID="your-project-id"
export GCS_BUCKET_NAME="coretemplate-files"
./setup-gcs-storage.sh
```

This creates:
- GCS bucket with proper permissions
- Service account for application access
- Kubernetes secret with credentials
- Folder structure for multi-tenancy
- CDN backend bucket

### 2. Apply GCS Secret

```bash
kubectl apply -f k8s/gcs-secret.yaml
```

### 3. Deploy Updated Microservicio

The microservicio deployment is already configured to use GCS. Just apply it:

```bash
kubectl apply -f k8s/microservicio-deployment.yaml
```

## Folder Structure

```
gs://coretemplate-files/
├── public/              # Publicly accessible files
│   ├── mostor/
│   │   ├── images/
│   │   │   ├── products/
│   │   │   └── logos/
│   │   └── assets/
│   ├── morelli/
│   └── grido-cliente1/
└── private/             # Private files (signed URLs required)
    ├── mostor/
    │   ├── documents/
    │   │   ├── invoices/
    │   │   └── reports/
    │   └── exports/
    │       └── csv/
    ├── morelli/
    └── grido-cliente1/
```

## Usage Examples

### Upload File (Public)

```javascript
const {uploadFile} = require('./gcs-integration');

// Upload product image (public)
const url = await uploadFile(
  'mostor',                    // tenant ID
  '/tmp/product.jpg',          // local file path
  'images/products/item1.jpg', // destination in GCS
  true                         // make public
);

console.log('Public URL:', url);
// https://storage.googleapis.com/coretemplate-files/public/mostor/images/products/item1.jpg
```

### Upload File (Private)

```javascript
// Upload invoice (private, signed URL)
const signedUrl = await uploadFile(
  'mostor',
  '/tmp/invoice.pdf',
  'documents/invoices/inv-001.pdf',
  false  // private
);

console.log('Signed URL (expires in 60 min):', signedUrl);
// https://storage.googleapis.com/coretemplate-files/private/mostor/...?signature=...
```

### Upload from Buffer (Multipart Upload)

```javascript
const {uploadFromBuffer} = require('./gcs-integration');

app.post('/api/upload', upload.single('file'), async (req, res) => {
  const tenantId = req.headers['x-tenant-id'];
  const fileName = `uploads/${Date.now()}-${req.file.originalname}`;
  
  const url = await uploadFromBuffer(
    tenantId,
    req.file.buffer,
    fileName,
    req.file.mimetype,
    true  // public
  );
  
  res.json({ url });
});
```

### Generate Signed URL for Existing File

```javascript
const {generateSignedUrl} = require('./gcs-integration');

// Generate 15-minute signed URL for private file
const url = await generateSignedUrl(
  'private/mostor/documents/invoice.pdf',
  15  // expires in 15 minutes
);
```

### List Files for Tenant

```javascript
const {listFiles} = require('./gcs-integration');

const files = await listFiles('mostor', 'public', 'images/');
console.log(files);
// [
//   { name: 'public/mostor/images/product1.jpg', size: 12345, ... },
//   { name: 'public/mostor/images/product2.jpg', size: 67890, ... }
// ]
```

### Delete File

```javascript
const {deleteFile} = require('./gcs-integration');

await deleteFile('mostor', 'images/old-product.jpg', true);
```

## CDN Configuration

### Option 1: Use Google Storage URLs (Default)

Files are automatically cached by Google's infrastructure:
```
https://storage.googleapis.com/coretemplate-files/public/mostor/image.jpg
```

### Option 2: Custom Domain with Cloud CDN

1. Create SSL certificate:
```bash
gcloud compute ssl-certificates create cdn-cert \
  --domains=cdn.yourdomain.com
```

2. Create HTTPS proxy:
```bash
gcloud compute target-https-proxies create cdn-proxy \
  --url-map=cdn-url-map \
  --ssl-certificates=cdn-cert
```

3. Create forwarding rule:
```bash
gcloud compute forwarding-rules create cdn-forwarding-rule \
  --global \
  --target-https-proxy=cdn-proxy \
  --ports=443
```

4. Point DNS:
```
cdn.yourdomain.com  A  <forwarding-rule-ip>
```

5. Access files via:
```
https://cdn.yourdomain.com/public/mostor/image.jpg
```

## Security Best Practices

### 1. Use Signed URLs for Sensitive Files

```javascript
// Don't make invoices public!
const url = await uploadFile(
  tenantId,
  invoicePath,
  'documents/invoices/inv.pdf',
  false  // ← private, requires signed URL
);
```

### 2. Validate Tenant Access

```javascript
// Ensure user can only access their tenant's files
app.get('/api/files/:filePath', async (req, res) => {
  const userTenantId = req.user.tenantId;
  const requestedPath = req.params.filePath;
  
  // Verify path starts with user's tenant
  if (!requestedPath.startsWith(`private/${userTenantId}/`)) {
    return res.status(403).json({ error: 'Access denied' });
  }
  
  const url = await generateSignedUrl(requestedPath, 15);
  res.json({ url });
});
```

### 3. Set Appropriate Expiration Times

```javascript
// Short expiration for sensitive documents
const invoiceUrl = await generateSignedUrl(path, 5);  // 5 minutes

// Longer for less sensitive
const reportUrl = await generateSignedUrl(path, 60);  // 1 hour
```

## Cost Optimization

### 1. Use Lifecycle Policies

Automatically delete old temporary files:

```bash
gsutil lifecycle set lifecycle-policy.json gs://coretemplate-files
```

`lifecycle-policy.json`:
```json
{
  "lifecycle": {
    "rule": [
      {
        "action": {"type": "Delete"},
        "condition": {
          "age": 30,
          "matchesPrefix": ["temp/", "uploads/temp/"]
        }
      },
      {
        "action": {"type": "SetStorageClass", "storageClass": "NEARLINE"},
        "condition": {
          "age": 90,
          "matchesPrefix": ["private/"]
        }
      }
    ]
  }
}
```

### 2. Use Appropriate Storage Classes

- **Standard**: Frequently accessed files (images, assets)
- **Nearline**: Accessed <1/month (old invoices)
- **Coldline**: Accessed <1/quarter (archives)
- **Archive**: Accessed <1/year (compliance backups)

### 3. Enable CDN Caching

CDN reduces egress costs by 30-50% for frequently accessed files.

## Monitoring

### Check Storage Usage

```bash
gsutil du -sh gs://coretemplate-files
```

### Check Per-Tenant Usage

```bash
gsutil du -sh gs://coretemplate-files/public/mostor/
gsutil du -sh gs://coretemplate-files/private/mostor/
```

### Monitor Costs

View in GCP Console:
- Cloud Storage → Bucket → Usage
- Monitoring → Dashboards → Cloud Storage

## Troubleshooting

### Permission Denied

```bash
# Verify service account has permissions
gsutil iam get gs://coretemplate-files

# Grant permissions if needed
gsutil iam ch serviceAccount:SA_EMAIL:objectAdmin gs://coretemplate-files
```

### Files Not Accessible

```bash
# Check if file exists
gsutil ls gs://coretemplate-files/public/mostor/

# Check file permissions
gsutil acl get gs://coretemplate-files/public/mostor/file.jpg
```

### CDN Not Caching

```bash
# Check cache headers
curl -I https://storage.googleapis.com/coretemplate-files/public/mostor/image.jpg

# Invalidate CDN cache
gcloud compute url-maps invalidate-cdn-cache cdn-url-map --path "/public/*"
```

## Migration from DigitalOcean Spaces

If you're migrating from DO Spaces:

```bash
# Install rclone
curl https://rclone.org/install.sh | sudo bash

# Configure DO Spaces source
rclone config

# Copy files to GCS
rclone copy do-spaces:bucket-name gs://coretemplate-files --progress
```

## Summary

- ✅ **Cost-effective**: $0.02/GB/month storage
- ✅ **Scalable**: Unlimited storage
- ✅ **Fast**: Global CDN caching
- ✅ **Secure**: Signed URLs for private files
- ✅ **Multi-tenant**: Folder-based isolation
- ✅ **Easy**: S3-compatible API

For more details, see: [examples/gcs-integration.js](file:///home/matias/Documentos/services/Proyectos/coretemplate/examples/gcs-integration.js)
