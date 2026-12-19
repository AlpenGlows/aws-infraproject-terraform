# Runbook: bring up → app online → tear down

The environment is created in the morning and destroyed at the end of the day
to keep costs down. Only the state bucket (`0-bootstrap`) stays.

## 0. Prepare (~2 min)

```bash
export AWS_PROFILE=<your-profile>
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
aws sso login --profile "$AWS_PROFILE"
aws sts get-caller-identity --region eu-central-1 --query Arn --output text
```

## 1. Bring the infrastructure up (~25-30 min)

```bash
./scripts/up-all.sh
```

Order: `1-network → 3-ecr → 2-jenkins → 4-eks (~15 min) → 5-platform`.
The script stops if any plan wants to destroy or replace a resource.

## 2. Access the tools

| Tool | How |
|---|---|
| Jenkins | SSM port-forward to the private instance, then `http://localhost:8080` |
| ArgoCD | `kubectl port-forward svc/argocd-server -n argocd 8080:443` |
| Grafana | `kubectl port-forward svc/kube-prometheus-stack-grafana -n monitoring 3000:80` |
| App | `https://alpenglow-voting.<your-domain>` and `https://result.alpenglow-voting.<your-domain>` |

Jenkins through SSM (no SSH, no open ports):

```bash
aws ssm start-session --target <jenkins-instance-id> \
  --document-name AWS-StartPortForwardingSession \
  --parameters '{"portNumber":["8080"],"localPortNumber":["8080"]}'
```

Admin password:

```bash
aws ssm get-parameter --name /alpenglow/jenkins/admin-password \
  --with-decryption --query Parameter.Value --output text
```

## 3. End of day (~25 min)

**1. Delete the root Application.** This cascades to all child Applications:
pods, Ingress → ALB, DNS records, PVC → EBS and Karpenter nodes.

```bash
kubectl delete application voting-apps -n argocd
```

**2. After 2-3 minutes, check that everything is gone:**

```bash
kubectl get applications,ingress -A; kubectl get pvc -A; kubectl get nodeclaims
```

**3. Destroy:**

```bash
ZONE_NAME=<your-domain> ./scripts/destroy-all.sh
```

The script checks for leftover Applications, Ingresses, nodeclaims, ALBs,
ExternalDNS records and EBS volumes before destroying anything, and explains
what to do if something is still there.

Order: `5-platform → 4-eks → 2-jenkins → 3-ecr → 1-network`.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `InvalidClientTokenId`, `InvalidGrantException` | SSO session expired → `aws sso login` |
| Jenkins not ready after `Apply complete!` | user_data still running (4-5 min): `sudo tail -n 40 /var/log/cloud-init-output.log` |
| Helm `context deadline exceeded` in Terraform | the pod is failing: `kubectl get pods` → `kubectl logs` |
| `cannot re-use a name that is still in use` | half-installed Helm release: `helm uninstall <name> -n <ns>`, then plan again |
| LB Controller cannot find the VPC | pods cannot reach IMDS (hop limit 1); `vpcId` is passed explicitly |
| `Module not installed` | new module or version → `terraform init` |
