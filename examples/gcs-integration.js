// Google Cloud Storage Integration Example
// Install: npm install @google-cloud/storage

const { Storage } = require('@google-cloud/storage');

// Initialize GCS client
const storage = new Storage({
    keyFilename: process.env.GOOGLE_APPLICATION_CREDENTIALS || '/var/secrets/google/key.json',
    projectId: process.env.GCS_PROJECT_ID
});

const bucketName = process.env.GCS_BUCKET_NAME || 'coretemplate-files';
const bucket = storage.bucket(bucketName);

/**
 * Upload a file to GCS
 * @param {string} tenantId - Tenant identifier
 * @param {string} filePath - Local file path or buffer
 * @param {string} destinationPath - Path in GCS (e.g., 'images/product.jpg')
 * @param {boolean} isPublic - Whether file should be publicly accessible
 * @returns {Promise<string>} - Public or signed URL
 */
async function uploadFile(tenantId, filePath, destinationPath, isPublic = false) {
    const folder = isPublic ? 'public' : 'private';
    const gcsPath = `${folder}/${tenantId}/${destinationPath}`;

    const file = bucket.file(gcsPath);

    // Upload file
    await bucket.upload(filePath, {
        destination: gcsPath,
        metadata: {
            contentType: 'auto', // Auto-detect content type
            metadata: {
                tenantId: tenantId,
                uploadedAt: new Date().toISOString()
            }
        }
    });

    if (isPublic) {
        // Make file public and return public URL
        await file.makePublic();
        return `https://storage.googleapis.com/${bucketName}/${gcsPath}`;
    } else {
        // Return signed URL for private files
        return await generateSignedUrl(gcsPath);
    }
}

/**
 * Generate a signed URL for temporary access to private files
 * @param {string} filePath - Path in GCS
 * @param {number} expiresInMinutes - URL expiration time
 * @returns {Promise<string>} - Signed URL
 */
async function generateSignedUrl(filePath, expiresInMinutes = 60) {
    const options = {
        version: 'v4',
        action: 'read',
        expires: Date.now() + expiresInMinutes * 60 * 1000,
    };

    const [url] = await bucket.file(filePath).getSignedUrl(options);
    return url;
}

/**
 * Upload from buffer (e.g., from multipart form upload)
 * @param {string} tenantId - Tenant identifier
 * @param {Buffer} buffer - File buffer
 * @param {string} destinationPath - Path in GCS
 * @param {string} contentType - MIME type
 * @param {boolean} isPublic - Whether file should be publicly accessible
 * @returns {Promise<string>} - Public or signed URL
 */
async function uploadFromBuffer(tenantId, buffer, destinationPath, contentType, isPublic = false) {
    const folder = isPublic ? 'public' : 'private';
    const gcsPath = `${folder}/${tenantId}/${destinationPath}`;

    const file = bucket.file(gcsPath);

    await file.save(buffer, {
        metadata: {
            contentType: contentType,
            metadata: {
                tenantId: tenantId,
                uploadedAt: new Date().toISOString()
            }
        }
    });

    if (isPublic) {
        await file.makePublic();
        return `https://storage.googleapis.com/${bucketName}/${gcsPath}`;
    } else {
        return await generateSignedUrl(gcsPath);
    }
}

/**
 * Delete a file from GCS
 * @param {string} tenantId - Tenant identifier
 * @param {string} filePath - Path in GCS
 * @param {boolean} isPublic - Whether file is in public folder
 */
async function deleteFile(tenantId, filePath, isPublic = false) {
    const folder = isPublic ? 'public' : 'private';
    const gcsPath = `${folder}/${tenantId}/${filePath}`;

    await bucket.file(gcsPath).delete();
}

/**
 * List files for a tenant
 * @param {string} tenantId - Tenant identifier
 * @param {string} folder - 'public' or 'private'
 * @param {string} prefix - Optional prefix to filter files
 * @returns {Promise<Array>} - List of files
 */
async function listFiles(tenantId, folder = 'public', prefix = '') {
    const [files] = await bucket.getFiles({
        prefix: `${folder}/${tenantId}/${prefix}`
    });

    return files.map(file => ({
        name: file.name,
        size: file.metadata.size,
        contentType: file.metadata.contentType,
        created: file.metadata.timeCreated,
        updated: file.metadata.updated
    }));
}

/**
 * Get file metadata
 * @param {string} tenantId - Tenant identifier
 * @param {string} filePath - Path in GCS
 * @param {boolean} isPublic - Whether file is in public folder
 * @returns {Promise<Object>} - File metadata
 */
async function getFileMetadata(tenantId, filePath, isPublic = false) {
    const folder = isPublic ? 'public' : 'private';
    const gcsPath = `${folder}/${tenantId}/${filePath}`;

    const [metadata] = await bucket.file(gcsPath).getMetadata();
    return metadata;
}

// Express.js example endpoint
const express = require('express');
const multer = require('multer');
const upload = multer({ storage: multer.memoryStorage() });

const app = express();

// Upload endpoint
app.post('/api/upload', upload.single('file'), async (req, res) => {
    try {
        const tenantId = req.headers['x-tenant-id'] || 'default';
        const isPublic = req.body.public === 'true';
        const folder = req.body.folder || 'uploads';

        const fileName = `${folder}/${Date.now()}-${req.file.originalname}`;

        const url = await uploadFromBuffer(
            tenantId,
            req.file.buffer,
            fileName,
            req.file.mimetype,
            isPublic
        );

        res.json({
            success: true,
            url: url,
            fileName: fileName
        });
    } catch (error) {
        console.error('Upload error:', error);
        res.status(500).json({ error: 'Upload failed' });
    }
});

// Get signed URL for private file
app.get('/api/files/:tenantId/:filePath(*)', async (req, res) => {
    try {
        const { tenantId, filePath } = req.params;
        const url = await generateSignedUrl(`private/${tenantId}/${filePath}`, 15);

        res.json({
            success: true,
            url: url,
            expiresIn: '15 minutes'
        });
    } catch (error) {
        console.error('Get file error:', error);
        res.status(500).json({ error: 'Failed to get file' });
    }
});

// List files for tenant
app.get('/api/files/:tenantId', async (req, res) => {
    try {
        const { tenantId } = req.params;
        const folder = req.query.folder || 'public';
        const prefix = req.query.prefix || '';

        const files = await listFiles(tenantId, folder, prefix);

        res.json({
            success: true,
            files: files
        });
    } catch (error) {
        console.error('List files error:', error);
        res.status(500).json({ error: 'Failed to list files' });
    }
});

module.exports = {
    uploadFile,
    uploadFromBuffer,
    generateSignedUrl,
    deleteFile,
    listFiles,
    getFileMetadata
};
