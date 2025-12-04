# GKE Multi-Tenant Architecture with Google Cloud Storage

## Architecture Diagram

```mermaid
graph TB
    subgraph Internet["🌐 Internet / Users"]
        U1["mostor.smartpanel.ar"]
        U2["morelli.smartpanel.ar"]
        U3["cliente1.grido.smartpanel.ar"]
        U4["cliente2.grido.smartpanel.ar"]
    end

    subgraph GCP["Google Cloud Platform"]
        subgraph LoadBalancing["Load Balancing & CDN"]
            LB["☁️ Google Cloud<br/>Load Balancer"]
            CDN["🌍 Cloud CDN<br/>(Global Edge Caching)"]
            LE["🔒 Let's Encrypt<br/>SSL Certificates"]
        end

        subgraph Ingress["Ingress Layer"]
            NGINX["NGINX Ingress<br/>Controller"]
            CM["cert-manager"]
        end

        subgraph GKE["GKE Cluster - Multi-Tenant Shared Backend"]
            subgraph Frontend["Frontend Services (Auto-Scale 2-10)"]
                SP["Smartpanel<br/>🔵🔵🔵<br/>HPA: 2-10 pods"]
                PW["Pida-web<br/>🔵🔵🔵<br/>HPA: 2-10 pods"]
            end

            subgraph Backend["Backend Services (Auto-Scale 2-10)"]
                PS["Parse Server<br/>🟢🟢🟢<br/>HPA: 2-10 pods"]
                API1["API-SQL-Apps<br/>🟢🟢<br/>HPA: 2-8 pods"]
                API2["API<br/>🟢🟢<br/>HPA: 2-8 pods"]
                MS["Microservicio<br/>🟢"]
                DB["Dashboard<br/>🟢"]
            end

            subgraph DataLayer["Data Layer"]
                MySQL["🗄️ MySQL<br/>100Gi PV<br/>500m-2000m CPU<br/>1-4Gi RAM"]
                Mongo["🗄️ MongoDB<br/>100Gi PV<br/>500m-2000m CPU<br/>1-4Gi RAM"]
            end

            subgraph Config["Configuration"]
                TCM["📋 ConfigMap<br/>Tenant Mapping"]
                SEC["🔐 Secrets<br/>DB, GCS, Registry"]
            end
        end

        subgraph Storage["Google Cloud Storage"]
            GCS["☁️ GCS Bucket<br/>gs://coretemplate-files<br/>💰 $0.02/GB/month"]
            PUB["📁 public/<br/>Product images<br/>Logos, Assets"]
            PRIV["🔒 private/<br/>Invoices, Reports<br/>CSV exports"]
        end
    end

    %% User connections
    U1 & U2 & U3 & U4 -->|Web Traffic| LB
    U1 & U2 & U3 & U4 -->|File Access| CDN

    %% Load Balancer flow
    LB --> NGINX
    LE -.->|SSL Certs| NGINX
    CM -.->|Manages| LE
    NGINX --> Frontend
    NGINX --> Backend

    %% CDN to Storage
    CDN -->|Cache & Serve| GCS
    GCS --> PUB
    GCS --> PRIV

    %% Backend to Data
    Frontend --> Backend
    Backend --> DataLayer
    PS --> MySQL
    PS --> Mongo
    API1 --> MySQL
    API2 --> MySQL

    %% Microservicio to GCS
    MS <-->|Upload/Download<br/>Files| GCS

    %% Config
    TCM -.->|Tenant IDs| Frontend
    TCM -.->|Tenant IDs| Backend
    SEC -.->|Credentials| Backend
    SEC -.->|GCS Keys| MS

    %% Styling
    classDef frontend fill:#4285f4,stroke:#1967d2,color:#fff
    classDef backend fill:#34a853,stroke:#188038,color:#fff
    classDef data fill:#fbbc04,stroke:#f29900,color:#000
    classDef storage fill:#ea4335,stroke:#c5221f,color:#fff
    classDef config fill:#9aa0a6,stroke:#5f6368,color:#fff
    classDef infra fill:#669df6,stroke:#1967d2,color:#fff

    class SP,PW frontend
    class PS,API1,API2,MS,DB backend
    class MySQL,Mongo data
    class GCS,PUB,PRIV,CDN storage
    class TCM,SEC config
    class LB,NGINX,CM,LE infra
```

## Component Details

### 🌐 Entry Points
- **Customer Domains**: Each tenant has unique FQDNs
- **Load Balancer**: Routes web traffic to Ingress
- **Cloud CDN**: Caches and serves files globally

### 🔐 Security & SSL
- **cert-manager**: Automates SSL certificate management
- **Let's Encrypt**: Free SSL certificates for all domains
- **Signed URLs**: Secure access to private files

### 🔵 Frontend Services (Blue)
- **Smartpanel**: Customer admin panel (2-10 pods)
- **Pida-web**: Marketplace frontend (2-10 pods)
- **Auto-scaling**: HPA based on CPU/memory

### 🟢 Backend Services (Green)
- **Parse Server**: Backend-as-a-Service (2-10 pods)
- **API Services**: Business logic APIs (2-8 pods each)
- **Microservicio**: File upload/download handler
- **Dashboard**: Parse Dashboard UI

### 🗄️ Data Layer (Orange)
- **MySQL**: Relational database (100Gi, production resources)
- **MongoDB**: Document database (100Gi, production resources)
- **Persistent Volumes**: GCE persistent disks

### ☁️ Storage Layer (Red)
- **Google Cloud Storage**: Object storage for files
  - **public/**: Product images, logos (publicly accessible)
  - **private/**: Invoices, reports, CSVs (signed URLs)
- **Cloud CDN**: Global edge caching for fast access
- **Cost**: $0.02/GB/month + egress

### 📋 Configuration (Gray)
- **Tenant ConfigMap**: Domain → Tenant ID mapping
- **Secrets**: Database credentials, GCS keys, registry access

## Data Flow

### Web Traffic Flow
```
User → Load Balancer → NGINX Ingress → Frontend/Backend → Databases
```

### File Access Flow
```
User → Cloud CDN → Google Cloud Storage (cached, fast)
```

### File Upload Flow
```
User → Frontend → Backend → Microservicio → Google Cloud Storage
```

## Key Features

✅ **Multi-Tenant**: Shared infrastructure, isolated data
✅ **Auto-Scaling**: HPA for all services (2-10 pods)
✅ **High Availability**: Multiple replicas, load balanced
✅ **Automatic SSL**: Let's Encrypt via cert-manager
✅ **Global CDN**: Fast file access worldwide
✅ **Cost-Effective**: Shared resources, pay-per-use storage
✅ **Scalable**: Unlimited storage, auto-scaling compute

## Cost Summary

| Component | Monthly Cost | Notes |
|-----------|--------------|-------|
| GKE Cluster | $300-1000 | 3-10 nodes, n1-standard-4 |
| Load Balancer | $20 | GCP LB |
| Persistent Disks | $40 | 200Gi total (MySQL + Mongo) |
| Cloud Storage | $10 | 500GB @ $0.02/GB |
| CDN + Egress | $400 | 5TB with CDN caching |
| **Total** | **~$770-1470/month** | Serves all customers |
| **Per Customer** | **~$10-20/month** | Amortized cost |

## Scalability

- **Compute**: Auto-scales from 6 pods to 80+ pods
- **Storage**: Unlimited (GCS scales automatically)
- **Customers**: Hundreds to thousands on same infrastructure
- **Files**: Petabytes if needed
- **Traffic**: Global CDN handles any load
