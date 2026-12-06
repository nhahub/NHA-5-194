# AdaptiveOps – Infrastructure (Ansible + Terraform)

**Owner:** Rana Ashraf Abu Elyazeed
**Covers:** FR-13, FR-14, NFR-05, NFR-06, NFR-07, US-09 — tests **T09** and **T10**

This part prepares the hosts that run the AdaptiveOps platform:

- **Ansible** configures any Ubuntu host with the tools the team needs (Docker, kubectl, kind, Helm) and clones this repository.
- **Terraform** creates a small, free-tier AWS environment (EC2 + Security Group + S3), which the **same Ansible playbook** then configures. Afterwards it is destroyed.

```text
           Terraform                        Ansible (site.yml)
  ┌───────────────────────────┐      ┌──────────────────────────────┐
  │ EC2 t3.micro (Ubuntu 24.04)│ ───► │ common   : base packages, repo│
  │ Security Group (SSH my IP) │      │ docker   : Docker + group     │
  │ Key pair                   │      │ k8s_tools: kubectl, kind, Helm│
  │ S3 bucket (private)        │      └──────────────────────────────┘
  └───────────────────────────┘              ▲
                                             │ same playbook
                                   Local Ubuntu host (WSL2 / VM)
```

---

## 1. Ansible – host setup (T09)

### Structure
```
ansible/
├── ansible.cfg
├── site.yml                     # main playbook
├── group_vars/all.yml           # pinned tool versions (NFR-06)
├── inventory/hosts.ini.example  # inventory template (copy to hosts.ini)
└── roles/
    ├── common/     # apt packages + clone project repo
    ├── docker/     # install Docker only if missing, enable service, docker group
    └── k8s_tools/  # kubectl, kind, Helm (pinned) + print versions
```

### Pinned versions
| Tool | Version |
|---|---|
| kubectl | v1.31.4 |
| kind | v0.24.0 |
| Helm | v3.16.3 |

### Run locally
```bash
cd ansible
cp inventory/hosts.ini.example inventory/hosts.ini
sed -i "s/YOUR_USER/$(whoami)/" inventory/hosts.ini
ansible all -m ping
ansible-playbook site.yml --ask-become-pass
```

### T09 result – idempotency (evidence in `ansible/evidence/`)
| Run | ok | changed | failed | Meaning |
|---|---|---|---|---|
| Run 1 | 12 | **1** | 0 | Host brought to the desired state (Helm installed) |
| Run 2 (same inputs) | 11 | **0** | 0 | No unintended changes → playbook is idempotent |

Host: Ubuntu 24.04 on WSL2. Final versions: Docker 29.7.2, kubectl v1.31.4, kind v0.24.0, Helm v3.16.3.

---

## 2. Terraform – feasible AWS subset (T10)

### Resources (6)
| Resource | Purpose |
|---|---|
| `aws_instance` (t3.micro, Ubuntu 24.04, 20 GB gp3) | Cloud Ubuntu host for the Ansible playbook |
| `aws_security_group` | SSH (22) only from the operator's IP |
| `aws_key_pair` | SSH key used by Ansible |
| `aws_s3_bucket` + `public_access_block` | Private bucket for artifacts/evidence |
| `random_id` | Unique bucket name |

**Scope decision:** EC2 and S3 were chosen as the feasible subset (design §8.3). RDS and ELB were not provisioned: the application runs locally on Kubernetes with MongoDB, so they are not needed and would add cost. EKS is out of scope.

### Run
```bash
cd terraform
ssh-keygen -t ed25519 -f ~/.ssh/adaptiveops -N ""
cp terraform.tfvars.example terraform.tfvars   # set my_ip_cidr
terraform init
terraform validate
terraform plan -out=adaptiveops.tfplan
terraform apply adaptiveops.tfplan

# configure the new instance with the same playbook
cd ../ansible
echo "[k8s_hosts]" > inventory/aws.ini
terraform -chdir=../terraform output -raw ansible_inventory_line >> inventory/aws.ini
ansible-playbook -i inventory/aws.ini site.yml

# cleanup
cd ../terraform
terraform destroy
```

### T10 result (evidence in `terraform/evidence/`)
| Step | Result |
|---|---|
| validate | `Success! The configuration is valid.` |
| plan | `6 to add, 0 to change, 0 to destroy` |
| apply | 6 resources created in `us-east-1` |
| Ansible on EC2 | `ok=13 changed=8 failed=0` (fresh host fully configured) |
| destroy | `6 destroyed` |
| Residual check | No instances, security groups, key pairs, buckets or state left |

### Cost & security (NFR-05, NFR-07)
- Free-tier instance type, lived only for the test window, then destroyed.
- SSH restricted to one `/32` IP; S3 public access fully blocked.
- `terraform.tfstate`, `terraform.tfvars`, plan files and real inventories are git-ignored. No secrets or keys are committed.
- All resources are tagged `Project=AdaptiveOps, Owner=Rana, ManagedBy=Terraform` for easy auditing.
