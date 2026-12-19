#!/usr/bin/env bash
# End of day: tear everything down in the correct order.
#   5-platform → 4-eks → 2-jenkins → 3-ecr → 1-network
# The bootstrap layer (state bucket) is never touched.
#
# Usage (from the repo root):
#   ZONE_NAME=example.com ./scripts/destroy-all.sh
#
# Stops at the first failed step. Re-running skips layers whose state is
# already empty and continues where it left off.

set -euo pipefail

REGION="eu-central-1"
CLUSTER="alpenglow-demo-eks"
ZONE_NAME="${ZONE_NAME:-example.com}" # public hosted zone used by ExternalDNS
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF="$ROOT/terraform"

ORDER="5-platform 4-eks 2-jenkins 3-ecr 1-network"

# ---------- helpers ----------

section() { printf '\n========== %s ==========\n' "$1"; }
fail()    { printf '\n❌ %s\n' "$1" >&2; exit 1; }

# does this layer's state contain any resources?
has_state() {
  local dir="$1"
  [ -d "$TF/$dir/.terraform" ] || terraform -chdir="$TF/$dir" init -input=false >/dev/null
  [ -n "$(terraform -chdir="$TF/$dir" state list 2>/dev/null)" ]
}

# EC2 instances launched by Karpenter (unknown to Terraform)
karpenter_ec2() {
  aws ec2 describe-instances --region "$REGION" \
    --filters "Name=tag:Name,Values=alpenglow-karpenter-node" \
              "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query "Reservations[].Instances[].InstanceId" --output text
}

# ---------- pre-flight checks ----------

section "Checks"

aws sts get-caller-identity --region "$REGION" --query Arn --output text \
  || fail "No AWS session. Is AWS_PROFILE set? (see docs/runbook.md)"

ZONE_ID="$(aws route53 list-hosted-zones-by-name --dns-name "$ZONE_NAME" \
  --query "HostedZones[?Name=='${ZONE_NAME}.' && Config.PrivateZone==\`false\`].Id | [0]" --output text)"
ZONE_ID="${ZONE_ID##*/}"
{ [ -n "$ZONE_ID" ] && [ "$ZONE_ID" != "None" ]; } || fail "Public hosted zone $ZONE_NAME not found. Set ZONE_NAME."

# if the cluster is up: are there leftover Applications, Ingresses or Karpenter nodes?
if aws eks describe-cluster --region "$REGION" --name "$CLUSTER" >/dev/null 2>&1; then
  aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER" >/dev/null

  # 1) ArgoCD Applications own the Ingresses; delete them first or ArgoCD recreates them
  APP="$( (kubectl get applications -A --no-headers 2>/dev/null || true) | wc -l | tr -d ' ')"
  if [ "$APP" != "0" ]; then
    kubectl get applications -A || true
    fail "$APP ArgoCD Application(s) still exist. Delete the root first: kubectl delete application voting-apps -n argocd (cascades to Ingress/ALB/DNS and PVC/EBS), wait 2-3 min, re-run."
  fi
  echo "✅ no ArgoCD Applications"

  # 2) Ingresses create ALBs (LB Controller) and DNS records (ExternalDNS).
  #    If 5-platform goes away first, the ALB is orphaned.
  ING="$( (kubectl get ingress -A --no-headers 2>/dev/null || true) | wc -l | tr -d ' ')"
  if [ "$ING" != "0" ]; then
    kubectl get ingress -A || true
    fail "$ING Ingress(es) still exist. Delete them, wait 1-2 min, re-run."
  fi
  echo "✅ no Ingresses"

  # 3) Karpenter nodes
  NC="$( (kubectl get nodeclaims --no-headers 2>/dev/null || true) | wc -l | tr -d ' ')"
  if [ "$NC" != "0" ]; then
    kubectl get nodeclaims || true
    fail "Karpenter still has $NC node(s). Delete the workloads, wait until 'kubectl get nodeclaims' is empty, re-run."
  fi
  echo "✅ no nodeclaims"
fi

# leftovers in AWS (also checked when the cluster is already gone)
# 4) ALB created by the LB Controller
ALB="$(aws elbv2 describe-load-balancers --region "$REGION" \
  --query "LoadBalancers[?starts_with(LoadBalancerName, 'alpenglow')].LoadBalancerName" --output text)"
[ -z "$ALB" ] || fail "ALB still exists: $ALB. If the Ingress was just deleted wait 1-2 min, otherwise delete the orphaned ALB."
echo "✅ no alpenglow ALB"

# 5) records written by ExternalDNS (A/AAAA/TXT).
#    The ACM validation CNAME belongs to Terraform and is removed by the 5-platform destroy.
DNS="$(aws route53 list-resource-record-sets --region "$REGION" --hosted-zone-id "$ZONE_ID" \
  --query "ResourceRecordSets[?contains(Name, 'alpenglow') && Type != 'CNAME'].[Name,Type]" --output text)"
[ -z "$DNS" ] || fail "ExternalDNS records still exist:
$DNS
If the Ingress was just deleted wait 1-2 min (ExternalDNS syncs every minute), otherwise delete them manually."
echo "✅ no alpenglow DNS records (except the ACM CNAME)"

# 6) EBS volumes created by the CSI driver (postgres/redis PVCs).
#    If the cluster goes away before the PVCs, the volumes are orphaned and keep costing money.
EBS="$(aws ec2 describe-volumes --region "$REGION" \
  --filters "Name=tag:ebs.csi.aws.com/cluster,Values=true" "Name=tag:Project,Values=alpenglow" \
  --query "Volumes[].[VolumeId,State]" --output text)"
[ -z "$EBS" ] || fail "EBS volumes still exist:
$EBS
If the Applications were just deleted wait 1-2 min. If the cluster is gone and the volume is 'available', delete it manually."
echo "✅ no alpenglow EBS volumes"

echo
echo "Will destroy (in this order): $ORDER"
read -r -p "Type 'yes' to continue: " ANSWER
[ "$ANSWER" = "yes" ] || fail "Cancelled."

# ---------- destroy in order ----------

for dir in $ORDER; do
  section "$dir"

  if ! has_state "$dir"; then
    echo "⏭️  State is empty, skipping."
    continue
  fi

  terraform -chdir="$TF/$dir" destroy -auto-approve -input=false

  # after 5-platform: make sure no Karpenter EC2 is left
  # (it would block the 4-eks and 1-network destroy and keep costing money)
  if [ "$dir" = "5-platform" ]; then
    for i in 1 2 3 4 5 6; do
      LEFT="$(karpenter_ec2)"
      [ -z "$LEFT" ] && break
      echo "⏳ Karpenter EC2 shutting down: $LEFT (attempt $i/6, 20 s)"
      sleep 20
    done
    [ -z "$(karpenter_ec2)" ] || fail "Karpenter EC2 still running: $(karpenter_ec2). Terminate it, then re-run."
    echo "✅ no Karpenter EC2 left"
  fi
done

section "Done"
echo "✅ Everything is down. The bootstrap layer (state bucket) is still in place."
