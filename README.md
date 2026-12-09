# AdaptiveOps — Automated E-Commerce Deployment Platform

**DEPI Graduation Project · Project 4**

An integrated DevOps platform that automates building, testing, deploying, monitoring and scaling a microservices e-commerce application. AdaptiveOps combines isolated candidate validation, versioned Kubernetes releases, automated image rollback and observable traffic management in a verified local environment, with a prepared AWS infrastructure automation path.

![Docker](https://img.shields.io/badge/Docker-Containerization-2496ED?logo=docker&logoColor=white) ![Jenkins](https://img.shields.io/badge/Jenkins-CI%2FCD-D24939?logo=jenkins&logoColor=white) ![Kubernetes](https://img.shields.io/badge/Kubernetes-Orchestration-326CE5?logo=kubernetes&logoColor=white) ![Traefik](https://img.shields.io/badge/Traefik-Routing-24A1C1?logo=traefikproxy&logoColor=white) ![Prometheus](https://img.shields.io/badge/Prometheus-Metrics-E6522C?logo=prometheus&logoColor=white) ![Grafana](https://img.shields.io/badge/Grafana-Dashboards-F46800?logo=grafana&logoColor=white) ![Terraform](https://img.shields.io/badge/Terraform-IaC-844FBA?logo=terraform&logoColor=white) ![Ansible](https://img.shields.io/badge/Ansible-Automation-EE0000?logo=ansible&logoColor=white)

[Overview](#overview) · [Architecture](#architecture) · [Quick start](#quick-start-existing-local-environment) · [CI/CD](#jenkins-cicd) · [Autoscaling](#autoscaling-and-load-balancing) · [Monitoring](#monitoring-and-observability) · [AWS](#infrastructure-automation) · [Results](#verification-results) · [Documentation](#documentation)

## Overview

Manual releases can introduce inconsistent environments, application failures and difficult recovery. AdaptiveOps brings the delivery lifecycle into a single repeatable workflow: package the application, validate a disposable candidate, deploy the same tested images, verify the live release, and restore the previous image references when deployment verification fails. Kubernetes maintains desired state, Traefik routes traffic, HPA adjusts replica counts, and Prometheus/Grafana provide operational visibility.

The project uses an existing React/Express e-commerce application as a realistic workload. Its core contribution is the integrated automation and infrastructure, not a new storefront implementation.

### Verified local highlights

| Result | Recorded observation |
|---|---|
| Versioned delivery | Five application images; nine Jenkins stages |
| Candidate testing | 7 smoke + 13 functional checks passed |
| Live verification | 3 read-only smoke checks passed; pre/post deployment checks recorded |
| Failure handling | Broken candidate rejected; simulated deployment failure rolled back |
| Persistence | 43 documents and collection fingerprints preserved after controlled MongoDB rollout |
| Scaling | 2 → 3 → 2 Ready product replicas |
| Controlled traffic | 299 HTTP 200 responses, zero failures in the final 5 requests/s trial |
| Observability | 12 healthy scrape targets; 16 Grafana queries executed, 15 returned data series |
| Infrastructure | Terraform static validation; local Ansible audit and existing-cluster checks passed |

> **Scope:** Verified on a private, single-node kind cluster. The updated AWS path is prepared but has not been fully executed on a fresh cloud host. These results are recorded integration evidence, not a guarantee of production readiness or a live CI status badge.

## Architecture

### Application traffic and runtime

```mermaid
flowchart LR
    Browser[Browser] -->|Loopback 8081| Traefik
    subgraph K8s[Local kind Kubernetes cluster]
      Traefik -->|/| FE[React / Nginx frontend]
      Traefik -->|auth and users| U[User service]
      Traefik -->|products and categories| P[Product service]
      Traefik -->|cart| C[Cart service]
      Traefik -->|orders and payments| O[Order service]
      U & P & C & O --> Mongo[MongoDB StatefulSet]
      Mongo --> PVC[Persistent volume claim]
      Kubelet --> MS[Metrics Server]
      MS --> HPA[Horizontal Pod Autoscaler]
      HPA -->|scale| P
      Prom[Prometheus] -->|scrape per pod| U & P & C & O
      Prom -->|scrape| Traefik
      Prom -->|scrape cAdvisor| Kubelet
      Prom --> KSM[kube-state-metrics]
      Grafana -->|query| Prom
    end
```

Traefik discovers Ready endpoints and normally balances directly to pod endpoints for these routes. Kubernetes Services supply stable discovery; the frontend uses same-origin API requests in the Kubernetes/CI build. HPA receives resource metrics through **Metrics Server**, independently of Prometheus monitoring.

### Delivery and feedback

```mermaid
flowchart LR
    GitHub -->|SCM polling on main| Jenkins
    Jenkins --> Build[Build and verify five images]
    Build --> CI[Isolated Compose tests]
    CI -->|pass| Load[Load and verify images in kind]
    CI -->|fail| Reject[Reject and clean up]
    Load --> Deploy[Save old refs and roll out images]
    Deploy --> Gate[HTTP and Prometheus release gate]
    Gate -->|pass| Accept[Archive and accept]
    Gate -->|fail after mutation| Restore[Restore old images]
    Restore --> Recover[Verify recovery and report failure]
    Prometheus --> Gate
```

The normal GitHub pipeline and the separate local validation job have distinct build histories. Terraform and Ansible provide a separate host/infrastructure preparation path rather than running as mandatory stages of each application deployment.

## Technology stack

| Layer | Technologies | Purpose |
|---|---|---|
| Application | React, Node.js, Express, MongoDB | Storefront and independent API services |
| Version control | Git, GitHub | Source history and SCM integration |
| Containers | Docker, Compose, Nginx | Build images and isolate test environments |
| Automation | Jenkins, Bash, Python | Build, test, deploy, verify and recover |
| Orchestration | Kubernetes, kind | Manage desired state and rollouts |
| Routing | Traefik | Same-origin traffic routing and load balancing |
| Autoscaling | Metrics Server, HPA | CPU-driven replica management |
| Observability | Prometheus, Grafana, kube-state-metrics, cAdvisor | Metrics, dashboards and deployment feedback |
| Infrastructure | Terraform, AWS | Declarative cloud resources |
| Configuration | Ansible | Host and platform preparation |

## Application components

| Component | Kubernetes Service port | Responsibility / route prefix |
|---|---:|---|
| Frontend | 3000 (container 80) | React storefront, `/` |
| User service | 3001 | Authentication and user management, `/api/auth`, `/api/users` |
| Product service | 3002 | Catalog and search, `/api/products`, `/api/categories` |
| Cart service | 3003 | Cart operations, `/api/cart` |
| Order service | 3004 | Order and payment-related operations, `/api/orders`, `/api/payments` |
| MongoDB | 27017 | Shared database instance with separate logical API databases |

The demonstration catalog contains 10 categories and 30 products. See the application and API guide at [`docs/APPLICATION.md`](docs/APPLICATION.md) (created in the reported final documentation update).

## Quick start: existing local environment

These commands are for the **already provisioned AdaptiveOps Ubuntu VM**, not a fresh installation. Do not apply legacy Deployment manifests over the live versioned release.

From the repository root:

```bash
systemctl is-active docker jenkins
kubectl --context kind-adaptiveops get nodes
bash infra/bin/presentation.sh start
bash infra/bin/presentation.sh check
```

The presentation helper establishes local forwards and checks the existing platform. If the VM has just restarted, allow the existing workloads to become Ready. Do not recreate the cluster or database to recover a closed port.

| Interface | Local URL |
|---|---|
| Storefront (Traefik) | http://127.0.0.1:8081 |
| Jenkins | http://127.0.0.1:8080 |
| Prometheus | http://127.0.0.1:9090 |
| Grafana | http://127.0.0.1:3000 |

Authenticate privately using owner-controlled credentials. Never display or commit signing secrets, Jenkins tokens, kubeconfig credentials, Grafana passwords, Terraform state or database backups.

### Read-only verification

```bash
kubectl --context kind-adaptiveops -n default get deploy,sts,pvc,hpa
kubectl --context kind-adaptiveops -n default get ingressroute
kubectl --context kind-adaptiveops -n default top pods
python3 ci/smoke_test.py http://127.0.0.1:8081
curl -fsS 'http://127.0.0.1:8081/api/products?search=Anker' | jq '.total'
```

Inspect deployed image references:

```bash
kubectl --context kind-adaptiveops -n default get deploy \
  -o custom-columns='NAME:.metadata.name,IMAGE:.spec.template.spec.containers[*].image'
```

Expected verified release: `build-4-5a53f0467ada` for each of the five application Deployments. Replica counts may change while HPA is active.

Close only the script-owned presentation forwards when finished:

```bash
bash infra/bin/presentation.sh stop
```

See the [presentation guide](docs/final-integration/06-PRESENTATION-GUIDE.md) for recovery procedures.

## Installation paths and prerequisites

For a new environment, use the [AWS deployment guide](docs/final-integration/11-AWS-DEPLOYMENT-GUIDE.md) and inspect the Ansible inventory and mode options before provisioning. The final fresh-host workflow has not been fully verified; do not confuse it with the tested existing-host recovery path.

The platform requires a Linux host, Git, Docker Engine and Compose, kind, kubectl, Helm, Python and required test dependencies, Jenkins (Java), and sufficient CPU, memory and disk capacity. The final local demonstration ran on a 12-vCPU VM with approximately 11 GiB usable RAM and 4 GiB swap. Disk headroom was only 6.4 GiB at the final recorded check; this is not a recommended fresh-host capacity.

For development, inspect [`docker-compose.yml`](docker-compose.yml) and the application guide before starting services. Configure authentication secrets securely and restrict exposed development ports to trusted local interfaces. The existing application retains inherited security limitations; do not expose this environment publicly. Development Compose is separate from the deployed kind application and is not the validated production or presentation path.

## Docker implementation

Five Dockerfiles package the frontend and four API services. Backend readiness reflects database connectivity, and the frontend's Kubernetes/CI build uses relative API base URLs.

| Environment | Purpose | Database |
|---|---|---|
| Developer Compose | Local application development | Development MongoDB |
| CI Compose override | Test the exact versioned candidate via a local Nginx gateway | Disposable project-owned MongoDB volume |
| kind Kubernetes | Run the accepted release and monitoring | Existing MongoDB StatefulSet and PVC |

The CI runner seeds its temporary database, performs tests, and removes project-owned containers, networks and volumes. It never intentionally mutates the live presentation database. See [`ci/test-candidate.sh`](ci/test-candidate.sh) and [`docker-compose.ci.yml`](docker-compose.ci.yml).

## Jenkins CI/CD

The declarative [`Jenkinsfile`](Jenkinsfile) implements nine stages:

| # | Stage | Purpose |
|---:|---|---|
| 1 | Checkout | Fetch source |
| 2 | Validate Configuration | Validate tools, files, identity and regression tests |
| 3 | Prepare Version | Assign versioned release tag |
| 4 | Build Docker Images | Build all five application images |
| 5 | Verify Docker Images | Inspect built images |
| 6 | Test Candidate Images | Run isolated smoke, seed and functional checks; clean up |
| 7 | Load Images into Kubernetes | Load tested images into kind |
| 8 | Verify Kubernetes Images | Confirm presence in the node image store |
| 9 | Deploy and Verify | Snapshot current references, roll out images, validate HTTP and metrics, recover if needed |

Image tags follow `build-<number>-<short-commit>`. The same tagged candidate images are used for testing and deployment. The deployment script saves the previous image references, uses a restricted Jenkins Kubernetes identity, opens temporary local verification forwards and archives release evidence.

### Failure handling and verified builds

| Jenkins job | Build | Recorded result |
|---|---:|---|
| `AdaptiveOps/CI-CD-Integration-Local` | 4 | SUCCESS: deployment and verification passed |
| `AdaptiveOps/CI-CD-Integration-Local` | 5 | FAILURE by design: broken candidate rejected before deployment |
| `AdaptiveOps/CI-CD-Integration-Local` | 6 | FAILURE by design: simulated deployment failure, previous images restored and recovery verified |
| `AdaptiveOps/CI-CD` | 8 | Historical successful release |
| `AdaptiveOps/CI-CD` | 9 | Historical SCM trigger and expired-authentication failure |

The integration validation job is disabled and retains historical evidence. The original job polls GitHub `main` approximately every two minutes. Pushing/merging into `main` can trigger a build; coordinate polling and check the queue before changing it. `disableConcurrentBuilds()` protects one job only, not multiple jobs sharing fixed ports or deployment resources.

Rollback restores application **image references**, not database writes, schemas, Git history or out-of-band configuration. Retain previous images. A recovered failed candidate must still report FAILURE.

The verified release was built from `5a53f0467ada`; later infrastructure changes were verified separately. An end-to-end build of the final repository revision remains pending. Renew Jenkins' scoped token through `ci/renew-jenkins-kubeconfig.sh` only when needed, using the regular VM owner terminal; do not reveal credentials.

## Automated testing

| Suite | Count | Scope |
|---|---:|---|
| Isolated smoke | 7 | Frontend, four service health routes, products, categories |
| Isolated functional | 13 | Registration, duplicate registration, login, search, cart persistence/isolation, order and payment-related behavior |
| Live smoke | 3 | Read-only frontend, product and category availability |
| Metrics regression | 5 | Release-specific fresh metrics, deltas, resets and observation behavior |

Run read-only live smoke checks using the Quick Start command. Run metrics logic regression tests without building containers:

```bash
python3 -m unittest ci.test_check_metrics
```

The state-changing functional suite belongs in the isolated candidate environment controlled by Jenkins; do not run it against the live demo database. Avoid new builds or tests under simultaneous load or low disk headroom.

## Kubernetes orchestration and persistence

The single-node kind cluster manages five application Deployments, Services, MongoDB StatefulSet and bound PVC, Traefik routes, HPA, Metrics Server and the monitoring namespace. Readiness controls eligible endpoints; rolling image updates preserve the application deployment configuration. Jenkins can patch only the intended named Deployments, with scoped access for verification forwards and monitoring. Docker daemon membership is nevertheless a host-level privilege.

A controlled MongoDB repair changed the readiness probe interval and timeout to 20 seconds. Its original StatefulSet, image, PVC and PV were retained. An isolated backup restoration and post-rollout comparison matched all 43 documents and collection fingerprints. This demonstrates persistent storage and recovery in the lab; it does not demonstrate database high availability.

## Autoscaling and load balancing

| Product-service HPA setting | Value |
|---|---|
| Minimum / maximum | 2 / 3 replicas |
| CPU utilization target | 60% of requested CPU |
| CPU request | 100m |
| Scale-up / down stabilization | 15 / 60 seconds |

The other four HPAs use a 70% CPU target and 2–5 replicas. HPA uses Metrics Server resource metrics and adjusts replica counts; Traefik and Kubernetes endpoints route incoming traffic to Ready replicas.

### Recorded experiment

| Metric | Final controlled trial |
|---|---:|
| Offered load | 5 requests/s |
| Duration | 60.1 s |
| HTTP 200 | 299 |
| Failures | 0 |
| p95 latency | 759.8 ms |
| Peak sampled HPA CPU | 211% of request |
| Ready replicas | 2 → 3 → 2 |
| Per-pod request counter increases | +135, +134, +32 |

The counters include observation traffic and therefore need not sum to the load generator's 299 requests. The earlier 15 requests/s pilot recorded 440 HTTP 200 responses and four timeouts. The 5 requests/s profile is the verified demonstration setting, not a universal capacity claim.

To demonstrate only after all services and MongoDB are Ready, two product pods are Ready, metrics are available and no build is running:

```bash
# Terminal 1
kubectl --context kind-adaptiveops -n default get hpa product-service-hpa -w
# Terminal 2
python3 infra/bin/autoscaling-demo.py --rps 5 --seconds 60
```

Observe actual transitions; the time to scale varies. Stop if the host experiences pressure or sustained errors. Use the [archived final experiment](docs/final-integration/evidence/hpa-final-5rps.txt) as fallback.

## Monitoring and observability

Prometheus scrapes four instrumented backend services per pod, Traefik, kube-state-metrics, cAdvisor and itself. Backend instrumentation tracks request counts, response codes and duration with normalized route labels. Grafana uses a provisioned Prometheus datasource and AdaptiveOps Overview dashboard.

The final recorded monitoring state contained 12 healthy scrape targets. All 16 dashboard queries executed successfully; 15 returned data series (the backend 5xx query had no series in the sampled successful window). Prometheus evaluates two local alert rules; external notification delivery and a separate Node Exporter deployment are not implemented.

Example PromQL queries:

```promql
up
sum by (pod) (rate(http_requests_total{service="product-service"}[1m]))
```

Jenkins evaluates fresh release-scoped targets, request/error counter deltas and a maximum 5% observed 5xx ratio. Stale or incomplete data, process resets and relevant replica changes are handled by the gate. Live observation traffic covers product/category reads, while isolated tests cover state-changing behavior. The gate does not establish complete production coverage of every route or replica.

Prometheus history is capped; Grafana UI-only changes are ephemeral because its SQLite storage is memory-backed. See [`monitoring/`](monitoring/) and [`ci/check_metrics.py`](ci/check_metrics.py).

## Infrastructure automation

### Terraform / AWS

The Terraform configuration describes configurable Ubuntu EC2 infrastructure attached to an explicitly selected existing VPC/subnet, restricted SSH security group, SSH key pair, encrypted gp3 storage, IMDSv2 and a private encrypted S3 bucket. Outputs support Ansible inventory generation. The S3 bucket is not currently a Jenkins artifact upload integration.

Recorded validation: formatting, provider initialization and static validation passed. The earlier AWS lifecycle evidence belongs to the original configuration; **the updated complete cloud execution remains deferred**. Static validation does not prove AWS account inventory, quota, networking, pricing or runtime success.

### Ansible

| Mode | Purpose |
|---|---|
| `audit` | Read-only existing-host inspection |
| `dependencies` | Install required packages and tools |
| `cluster` | Prepare or validate kind |
| `bootstrap` | Prepare the platform, optional Jenkins and add-ons |

The local audit passed with zero changes, and existing-cluster checks preserved the original node. Fresh dependency installation and complete fresh-host bootstrap remain unverified. See the [AWS guide](docs/final-integration/11-AWS-DEPLOYMENT-GUIDE.md) before executing provisioning. AWS operations require explicit approval and cost review.

Safe static/local checks (initializing Terraform may download providers):

```bash
terraform -chdir=infra/terraform fmt -check -recursive
terraform -chdir=infra/terraform validate
(cd infra/ansible && ansible-playbook site.yml --syntax-check)
(cd infra/ansible && ansible-playbook site.yml --check)
```

Run Terraform validation after appropriate provider initialization. Never commit sensitive state, plans, tfvars or private SSH keys.

## Repository structure

```text
backend/                    Four Express microservices
frontend/                   React storefront and frontend Dockerfile
ci/                         Build, test, deploy, metrics and token renewal scripts
smokeTest/                  Functional Python tests
k8s/                        Workloads, Services, HPA, routing and RBAC
monitoring/                 Prometheus and Grafana resources
infra/
  ansible/                  Host and platform automation
  terraform/                AWS infrastructure code
  bin/                      kind preparation and demo helpers
docs/                       Application and final integration documentation
  final-integration/        Reports, runbooks, evidence
Jenkinsfile                 Declarative CI/CD pipeline
docker-compose.yml          Development Compose
docker-compose.ci.yml       Isolated candidate override
README.md                   Project entry point
```

## Verification results

The [verification report](docs/final-integration/04-VERIFICATION-REPORT.md) and [evidence directory](docs/final-integration/evidence/) record the local tests. Key records:

- [Successful Jenkins deployment](docs/final-integration/evidence/jenkins-success.txt)
- [Candidate rejection](docs/final-integration/evidence/jenkins-reject.txt)
- [Rollback and recovery](docs/final-integration/evidence/jenkins-rollback.txt)
- [MongoDB restoration rehearsal](docs/final-integration/evidence/mongodb-backup-rehearsal.txt)
- [Controlled MongoDB rollout](docs/final-integration/evidence/mongodb-controlled-rollout.txt)
- [Final platform status](docs/final-integration/evidence/final-platform.txt)
- [5 requests/s HPA trial](docs/final-integration/evidence/hpa-final-5rps.txt) and [higher-load pilot](docs/final-integration/evidence/hpa-pilot.txt)
- [Prometheus target health](docs/final-integration/evidence/prometheus-final-targets.txt) and [Grafana panels](docs/final-integration/evidence/grafana-final-panels.txt)
- [Static infrastructure validation](docs/final-integration/evidence/static-validation.txt)

## Engineering challenges and solutions

| Challenge | Integration response |
|---|---|
| Expired Kubernetes authentication | Short-lived scoped identity renewal helper |
| Candidate environment reliability | Database-aware health and isolated MongoDB checks |
| MongoDB readiness instability | Controlled probe timing repair and fingerprint verification |
| Traefik / Grafana startup | Startup allowances and provisioned, lightweight monitoring configuration |
| Incomplete release metrics | Per-pod release labels, freshness and counter-delta checks |
| Autoscaling reliability | Metrics Server, HPA configuration and bounded experimental tuning |
| Resource pressure | Increased VM allocation and persistent swap; sequential builds/tests |
| Recovery confidence | Archived image references and explicit recovery verification |

## Team contributions

The integration review establishes the following contribution identities from Git authorship and merged PRs. This is an implementation contribution summary, not a substitute for the official DEPI roster.

| Contributor | Original responsibility |
|---|---|
| Amer Hossam — Team Leader | Jenkins CI/CD, test integration, deployment, rollback, SCM integration and final coordination |
| Jana Elwalily | Docker containerization and application networking |
| Abdelrhman | Kubernetes, Traefik, catalog seeding and functional testing |
| Rana Ashraf | Terraform, AWS infrastructure and Ansible |
| Rahma | Prometheus, Grafana and deployment monitoring |

AI-assisted final integration preserved the original team work, repaired compatibility and readiness, strengthened metrics verification, added operational autoscaling and collected end-to-end evidence. See the [team changes report](docs/final-integration/05-TEAM-CHANGES.md).

## Security and known limitations

- Private local lab, single node and single database replica; no claim of high availability or production readiness.
- Legacy JWT signing fallback was reported in GitHub history; treat the signing value as compromised. Removal from current source alone is insufficient. Secure runtime configuration and a coordinated signing rotation remain pending. Do not publish the value or expose this environment publicly.
- Inherited application authorization gaps, development port exposure and critical dependency advisories require remediation; major Mongoose upgrade deferred.
- Docker daemon access is privileged despite namespace-scoped Kubernetes RBAC. Private kind kubelet certificate exceptions are lab-specific.
- Rollback is image-level; separate recovery is needed for database writes, schemas and configuration.
- Shared disk and compute constrain builds and load tests. The final sample had 6.4 GiB free; ensure adequate headroom and exclusive deployment access before new builds. Do not globally prune rollback images.
- Higher traffic caused timeouts. Bounded 5 requests/s success is a measured local result, not a capacity guarantee.
- External alert delivery, a separate Node Exporter, final AWS provisioning, fresh-host bootstrap and a complete build of the exact latest revision remain unverified or deferred as appropriate.

Future work: multi-node orchestration, database HA, secure authentication and ownership enforcement, dependency updates, registry integration, external alerting, centralized logging, fresh AWS verification and broader performance testing.

## Documentation

| Document | Purpose |
|---|---|
| [Application and API guide](docs/APPLICATION.md) | Storefront and API documentation (reported final documentation update) |
| [Status](docs/final-integration/00-STATUS.md) | Implementation checkpoint |
| [Audit](docs/final-integration/01-AUDIT.md) | Baseline inspection |
| [Implementation journal](docs/final-integration/02-IMPLEMENTATION-JOURNAL.md) | Integration history |
| [Architecture](docs/final-integration/03-FINAL-ARCHITECTURE.md) | Runtime and delivery diagrams |
| [Verification report](docs/final-integration/04-VERIFICATION-REPORT.md) | Recorded results |
| [Team contributions](docs/final-integration/05-TEAM-CHANGES.md) | Preserved work and repairs |
| [Presentation guide](docs/final-integration/06-PRESENTATION-GUIDE.md) | Live demo runbook |
| [Known limitations](docs/final-integration/07-KNOWN-LIMITATIONS.md) | Scope and caveats |
| [Final handoff](docs/final-integration/08-FINAL-HANDOFF.md) | Operational handoff |
| [Technical explanation](docs/final-integration/09-CODE-AND-TECHNICAL-EXPLANATION.md) | Implementation details |
| [Discussion Q&A](docs/final-integration/10-GRADUATION-DISCUSSION-QA.md) | Examiner preparation |
| [AWS guide](docs/final-integration/11-AWS-DEPLOYMENT-GUIDE.md) | Prepared cloud path |
| [Security assessment](docs/final-integration/12-SECURITY-ASSESSMENT.md) | Reported final documentation update |
| [GitHub integration checklist](docs/final-integration/13-GITHUB-INTEGRATION-CHECKLIST.md) | Reported final documentation update |
| [Verification evidence](docs/final-integration/evidence/) | Sanitized logs and experimental records |

## License

See the repository's [LICENSE](LICENSE) and retained upstream application attribution.

---

**AdaptiveOps — from source code to a verified, observable application release.**
