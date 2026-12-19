# AWS EKS GitOps Platform with Terraform

End-to-end CI/CD platform on AWS, built entirely with Terraform:
**Jenkins** builds and packages the app, **ECR** stores images and Helm charts,
**ArgoCD** deploys them to **EKS**, **Karpenter** scales the nodes, and the app is
served over HTTPS through an **ALB** with **Route 53** and **ACM**. Monitoring runs on
**kube-prometheus-stack**.

The demo workload is the classic voting app (vote / result / worker + Redis + Postgres),
kept in a separate application repository with its own Jenkinsfile and Helm chart.

## Architecture

```mermaid
flowchart LR
    dev[Developer] -->|git push| git[(App repo<br/>GitLab)]
    git -->|poll SCM| jenkins[Jenkins<br/>EC2, private subnet]
    jenkins -->|docker push<br/>helm push| ecr[(Amazon ECR<br/>images + OCI charts)]
    ecr -->|new chart 1.0.*| argocd[ArgoCD]
    git -->|Application manifests| argocd
    argocd -->|deploy| eks[EKS workloads<br/>Karpenter nodes]
    eks --- alb[ALB<br/>LB Controller]
    alb --- r53[Route 53<br/>ExternalDNS + ACM]
    user[User] -->|HTTPS| r53
```

```mermaid
flowchart TB
    subgraph VPC["VPC 10.0.0.0/16 (2 AZs)"]
        subgraph public["Public subnets"]
            ALB[ALB]
            NAT[NAT gateway]
        end
        subgraph private["Private subnets"]
            J[Jenkins EC2]
            SYS["EKS system nodes (2x t3.medium)<br/>Karpenter · ArgoCD · ESO · LB Controller · ExternalDNS · Prometheus"]
            KN["Karpenter nodes (t3.small–large, on-demand)<br/>vote · result · worker · redis · postgres"]
        end
    end
    SSM[(SSM Parameter Store)] -.->|secrets at boot| J
    SSM -.->|External Secrets Operator| SYS
```

## Repository layout

Each layer is a separate Terraform root module with its own remote state.
Layers read each other's outputs through `terraform_remote_state`.

| Layer | What it creates |
|---|---|
| `terraform/0-bootstrap` | S3 state bucket (versioning, encryption, public access block, `prevent_destroy`) |
| `terraform/1-network` | VPC, public/private subnets in 2 AZs, NAT, route tables, EKS/Karpenter discovery tags. Uses the local `modules/network` module |
| `terraform/2-jenkins` | Jenkins on EC2: IAM role, no-ingress security group, generated admin password, fully automated setup with user_data + JCasC + Job DSL |
| `terraform/3-ecr` | 3 image repositories + 1 OCI Helm chart repository (immutable tags, scan on push, lifecycle policy) |
| `terraform/4-eks` | EKS 1.36, managed system node group, core add-ons (VPC CNI with NetworkPolicy, Pod Identity, CoreDNS, kube-proxy, EBS CSI), Karpenter IAM/SQS/EventBridge |
| `terraform/5-platform` | Karpenter (Helm + NodePool), AWS LB Controller, ACM, ExternalDNS, External Secrets Operator, ArgoCD (+ app-of-apps), kube-prometheus-stack |
| `scripts/` | `up-all.sh` / `destroy-all.sh` for the daily bring-up and teardown |
| `docs/runbook.md` | Day-to-day operating steps and troubleshooting |

## CI/CD flow

1. A push to the app repository is picked up by Jenkins (poll SCM every 5 minutes; Jenkins is private, so no webhook).
2. Jenkins builds the `vote`, `result` and `worker` images and pushes them to ECR, tagged with the build number.
3. Jenkins packages the Helm chart as `1.0.<build number>` and pushes it to the ECR OCI repository.
4. ArgoCD tracks `targetRevision: "1.0.*"`, picks up the newest chart and syncs it (automated prune + self-heal).
5. The Ingress creates an ALB (LB Controller), ExternalDNS writes the Route 53 record and ACM provides the certificate.

Jenkins never touches the cluster. All deployments go through ArgoCD.

## Design decisions

### Security
- **No secrets in code or in Terraform state.** GitLab deploy tokens and the Grafana password are created manually in SSM Parameter Store. Jenkins reads them at boot, and ESO syncs them into Kubernetes. `data "aws_ssm_parameter"` is avoided on purpose, because it would copy the value into state.
- **Jenkins has no inbound rules.** It sits in a private subnet and is reached through an SSM Session Manager port-forward: no SSH keys, no public IP.
- **`set +x` around secret handling** in user_data, so values never reach the cloud-init log. Secrets are passed to Jenkins through a root-only systemd drop-in.
- **Least-privilege IAM via EKS Pod Identity** for every controller (Karpenter, EBS CSI, LB Controller, ExternalDNS, ESO). Each role is scoped to specific ECR repositories and SSM paths.
- **Guardrail for a shared DNS zone:** ExternalDNS gets an explicit `Deny` on any record not matching `alpenglow-*`. Even a misconfiguration cannot touch other teams' records. ACM validation never overwrites existing records.
- **Short-lived registry credentials:** ESO generates an ECR token for ArgoCD and refreshes it every hour (tokens expire after 12 h).
- NetworkPolicy enforcement is on (VPC CNI), ECR tags are immutable and images are scanned on push.

### Reliability and cost
- **System / workload split:** two tainted (`CriticalAddonsOnly`) system nodes run the controllers. Application pods land on Karpenter nodes, which scale to zero when idle and are capped at 8 vCPUs.
- **The environment is destroyed every night.** The scripts enforce the correct order and refuse to continue while there are leftovers Terraform does not know about: ArgoCD Applications, Ingresses/ALBs, ExternalDNS records, Karpenter EC2 instances, EBS volumes.
- **`up-all.sh` never applies a plan that destroys or replaces a resource.** It stops for manual review instead.
- Native S3 state locking (`use_lockfile`), versioned state bucket.
- Karpenter's AWS side lives in `4-eks` and its Helm release in `5-platform`, so the destroy order lets Karpenter terminate its own nodes before the cluster goes away.

## Getting started

### Prerequisites
- Terraform >= 1.5, AWS CLI v2, kubectl, Helm
- An AWS account and an existing public Route 53 hosted zone
- An application repository with a `Jenkinsfile`, a Helm chart and ArgoCD `Application` manifests under `argocd/apps/`

### 1. Replace the placeholders

| Placeholder | Where |
|---|---|
| `your-tfstate-bucket` | every `backend.tf` and `data.tf`, `0-bootstrap/variables.tf` |
| `example.com` / `alpenglow-voting.example.com` | `5-platform/variables.tf` (`hosted_zone_name`, `app_domain`) |
| `https://gitlab.com/your-group/example-voting-app.git` | `2-jenkins/variables.tf`, `5-platform/variables.tf` |

```bash
grep -rl your-tfstate-bucket terraform | xargs sed -i '' 's/your-tfstate-bucket/<my-bucket>/g'   # macOS sed
```

### 2. Create the manual secrets in SSM

```bash
aws ssm put-parameter --name /alpenglow/jenkins/gitlab-user          --type String       --value <deploy-token-username>
aws ssm put-parameter --name /alpenglow/jenkins/gitlab-token         --type SecureString --value <deploy-token>
aws ssm put-parameter --name /alpenglow/argocd/gitlab-user           --type String       --value <deploy-token-username>
aws ssm put-parameter --name /alpenglow/argocd/gitlab-token          --type SecureString --value <deploy-token>
aws ssm put-parameter --name /alpenglow/monitoring/grafana-admin-password --type SecureString --value "$(openssl rand -base64 18)"
```

### 3. Deploy

```bash
cd terraform/0-bootstrap && terraform init && terraform apply   # once
cd ../.. && ./scripts/up-all.sh                                  # network → ecr → jenkins → eks → platform
```

### 4. Tear down

```bash
kubectl delete application voting-apps -n argocd   # removes app, ALB, DNS records, volumes
ZONE_NAME=example.com ./scripts/destroy-all.sh
```

See [docs/runbook.md](docs/runbook.md) for access to Jenkins, ArgoCD and Grafana and for troubleshooting.

## Tech stack

| Area | Tools |
|---|---|
| IaC | Terraform (AWS, Helm, Random providers), official `terraform-aws-modules` (EKS, ECR, ACM, Pod Identity) |
| Compute | Amazon EKS 1.36, Karpenter 1.14, EC2 (Amazon Linux 2023) |
| CI | Jenkins (JCasC, Job DSL, Docker, Helm 4) |
| CD | ArgoCD (app-of-apps, OCI Helm from ECR) |
| Networking | VPC, NAT, AWS Load Balancer Controller, Route 53, ExternalDNS, ACM |
| Secrets | SSM Parameter Store, External Secrets Operator |
| Storage | EBS CSI driver (gp3) |
| Observability | kube-prometheus-stack (Prometheus, Grafana, Alertmanager) |

## Possible next steps
- Trigger builds from webhooks instead of polling, and add a manual approval gate before production syncs
- Centralised logging with Loki
- Application-level metrics and dashboards for the voting app
- Multi-AZ NAT gateways and spot capacity for a production setup
