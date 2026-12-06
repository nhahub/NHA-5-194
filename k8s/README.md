# AdaptiveOps – Kubernetes Deployment Guide 

Welcome to the Kubernetes deployment guide for **AdaptiveOps**!

This guide walks you through deploying our e-commerce microservices application on a local Kubernetes cluster using **kind**, managing Traefik with **Helm**, and exposing the application through **Traefik IngressRoute**.


---

## 📋 Architecture Overview

Our application consists of five application services and MongoDB.

| Component | Kubernetes Service Port |
|---|---:|
| Frontend | 3000 |
| User Service | 3001 |
| Product Service | 3002 |
| Cart Service | 3003 |
| Order Service | 3004 |
| MongoDB | 27017 |

We use:

- **kind:** Runs our local Kubernetes cluster.
- **Helm:** Installs and manages Traefik.
- **Traefik:** Acts as our reverse proxy and Ingress Controller.
- **MongoDB:** Stores application data.
- **Kubernetes Deployments:** Manage application replicas.
- **StatefulSet and PVC:** Manage MongoDB and persistent storage.
- **HPA:** Automatically scales application replicas based on CPU utilization.

### Request flow

```text
                 Browser
                    |
                    v
             Traefik Ingress
                    |
          +---------+---------+
          |         |         |
          v         v         v
       Frontend   Backend   Backend
                  Services
                    |
                    v
                 MongoDB
```

---

# 1. Prerequisites

Before starting, make sure you have:

- Docker running.
- kubectl installed.
- kind installed.
- Helm installed.
- The AdaptiveOps repository cloned.
- Application Docker images available to your kind cluster.

Check the installed tools:

```bash
docker --version
kubectl version --client
kind version
```

---

# 2. Check Your Kubernetes Cluster

We use kind to run Kubernetes locally.

Check whether your cluster already exists:

```bash
kind get clusters
```

Check your Kubernetes nodes:

```bash
kubectl get nodes
```

Check your current context:

```bash
kubectl config current-context
```

If the cluster is already running, you're ready to continue.

---

# 3. Install Helm

Helm is a package manager for Kubernetes. We'll use it to install Traefik without manually creating all its Kubernetes resources.

### Step 1: Install curl

```bash
sudo apt update
sudo apt install -y curl
```

### Step 2: Install Helm 3

```bash
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

### Step 3: Verify the installation

```bash
helm version
```

You should see the installed Helm version.

---

# 4. Install Traefik Using Helm

Traefik will act as the entry point for our application.

### Step 1: Add the Traefik Helm repository

```bash
helm repo add traefik https://traefik.github.io/charts
helm repo update
```


### Step 2: Install Traefik (disable gateway)

```bash
helm install traefik traefik/traefik \
  --namespace traefik --create-namespace \
  --set ingressRoute.dashboard.enabled=true \
  --set ingressRoute.dashboard.matchRule='Host(`dashboard.localhost`)' \
  --set ingressRoute.dashboard.entryPoints={web} \
  --set providers.kubernetesGateway.enabled=false \
  --set gateway.listeners.web.namespacePolicy.from=All
```

### Step 3: Verify Traefik

```bash
helm list -n traefik
kubectl get pods -n traefik
kubectl get svc -n traefik
```

Wait until the Traefik pod is running and ready.

> **Note:** Our project uses Traefik's IngressRoute CRD. Make sure the Traefik chart has its Kubernetes CRD provider enabled and its CRDs installed.

---


# 5. Deploy MongoDB

MongoDB is the database used by our microservices.

We deploy it using:

- A StatefulSet to manage the database Pod.
- A PersistentVolumeClaim to request persistent storage.
- A Service to make MongoDB accessible inside the cluster.

Apply the MongoDB manifests:

```bash
kubectl apply -f k8s/mongodb.yml
```

Check the MongoDB resources:

```bash
kubectl get pods
kubectl get statefulsets
kubectl get pvc
kubectl get svc
```

Make sure MongoDB is running and its PVC is bound.

Our database uses port `27017`.

The microservices connect to MongoDB through the Kubernetes Service name:

```text
mongodb:27017
```

The application uses separate databases for its services:

- `ecommerce_users`
- `ecommerce_products`
- `ecommerce_carts`
- `ecommerce_orders`

---

# 6. Deploy the Application Services

Now it's time to deploy our microservices!

Our application contains:

1. User Service
2. Product Service
3. Cart Service
4. Order Service
5. Frontend

Apply the application manifests:

```bash
kubectl apply -f <application-manifests-directory>/
```

to apply all:
```bash
kubectl apply -f .
```

Check the Deployments:

```bash
kubectl get deployments
```

Check the Pods:

```bash
kubectl get pods
```

Check the Services:

```bash
kubectl get svc
```

All application Pods should eventually become `Running` and `Ready`.

### Check Service endpoints

```bash
kubectl get endpoints
```

This helps verify that Kubernetes Services can discover their application Pods.

---

# 7. Configure Readiness Probes

Readiness probes help Kubernetes determine whether an application is ready to receive traffic.

Our setup uses:

- MongoDB readiness check using `mongosh` and a database ping.
- HTTP readiness checks on the backend `/health` endpoints.
- An HTTP readiness check on the frontend `/` endpoint.

You can inspect the configured probes with:

```bash
kubectl describe pods
```

Look for the `Readiness` section.

---

# 8. Configure Horizontal Pod Autoscaling (HPA)

We use Kubernetes HPA to automatically adjust application replicas based on CPU utilization.

Our Product Service HPA configuration:

| Setting | Value |
|---|---:|
| Minimum replicas | 2 |
| Maximum replicas | 5 |
| CPU target | 70% |

Check the HPA:

```bash
kubectl get hpa
```

Check current resource usage:

```bash
kubectl top pods
```

> **Note:** Perform a load test and verify scale-up and scale-down behavior.

---

# 9. Configure Traefik IngressRoute

Now we connect Traefik to our application Services.

IngressRoute is a Traefik-specific Kubernetes Custom Resource.

Our routing configuration sends incoming requests directly to the application Services.

> **Note:** You can use Nginx reverse proxy (not recommended) [instructions below]

| Path | Destination |
|---|---|
| `/` | frontend |
| `/api/auth` | user-service |
| `/api/users` | user-service |
| `/api/products` | product-service |
| `/api/categories` | product-service |
| `/api/cart` | cart-service |
| `/api/orders` | order-service |
| `/api/payments` | order-service |

Apply the IngressRoute manifest:

```bash
kubectl apply -f k8s/ingress/adaptiveops-ingress.yml
```

Check the resource:

```bash
kubectl get ingressroutes
```

Inspect it:

```bash
kubectl describe ingressroute adaptiveops-ingressroute
```

Traefik now has routing rules for the frontend and backend microservices.

---

# 10. Access the Application

For a local test, we can temporarily forward traffic to Traefik.

Run:

```bash
kubectl port-forward svc/traefik -n traefik 8080:80
```

Keep this terminal running.

Open your browser:

```text
http://localhost:8080
```

You should see the AdaptiveOps frontend.

You can also test the API routes using your browser or curl, for example:

```bash
curl http://localhost:8080/api/products
```

The response depends on the API endpoint and available application data.


---


### Option B: Nginx Reverse Proxy

Alternatively, you can use our Nginx reverse proxy.

Nginx uses a ConfigMap containing the routing rules and forwards requests to the frontend and backend Services.

To use Nginx instead of Traefik, apply the Nginx manifests:

```bash
kubectl apply -f k8s/nginx_proxy/configMap.yml
kubectl apply -f k8s/nginx_proxy/nginx-proxy.yml
```

Verify the deployment:

```bash
kubectl get pods
kubectl get svc
```

**Important:** You only need one of these options as your external routing layer. If you choose Nginx, you can skip the Traefik installation and IngressRoute configuration steps.

Both options route traffic to the same frontend and backend Kubernetes Services. The database and application deployments remain unchanged.

---




