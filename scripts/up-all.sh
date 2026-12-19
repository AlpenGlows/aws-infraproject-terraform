#!/usr/bin/env bash
# Morning: bring everything up in the correct order.
#   1-network → 3-ecr → 2-jenkins → 4-eks → 5-platform
#
# Usage (from the repo root):
#   ./scripts/up-all.sh
#
# Each layer is planned first. If the plan DESTROYS or REPLACES anything the
# script stops without applying, so the plan can be reviewed by hand.
# Otherwise the saved plan is applied (nothing changes between plan and apply).
#
# Stops at the first failed step. Re-running skips layers with no changes.

set -euo pipefail

REGION="eu-central-1"
CLUSTER="alpenglow-demo-eks"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF="$ROOT/terraform"

ORDER="1-network 3-ecr 2-jenkins 4-eks 5-platform"

section() { printf '\n========== %s ==========\n' "$1"; }
fail()    { printf '\n❌ %s\n' "$1" >&2; exit 1; }

section "Checks"
aws sts get-caller-identity --region "$REGION" --query Arn --output text \
  || fail "No AWS session. Is AWS_PROFILE set? (see docs/runbook.md)"

echo
echo "Will create (in this order): $ORDER"
echo "Note: 4-eks takes ~15 min."
read -r -p "Type 'yes' to continue: " ANSWER
[ "$ANSWER" = "yes" ] || fail "Cancelled."

for dir in $ORDER; do
  section "$dir"
  D="$TF/$dir"
  PLAN="$D/up-all.tfplan" # *.tfplan is git-ignored

  [ -d "$D/.terraform" ] || terraform -chdir="$D" init -input=false

  # -detailed-exitcode: 0 = no changes, 2 = changes, 1 = error
  set +e
  terraform -chdir="$D" plan -input=false -detailed-exitcode -out="$PLAN"
  CODE=$?
  set -e

  if [ "$CODE" = "0" ]; then
    echo "✅ No changes, already up."
    rm -f "$PLAN"
    continue
  fi
  [ "$CODE" = "2" ] || fail "$dir plan failed."

  SUMMARY="$(terraform -chdir="$D" show -no-color "$PLAN" | grep -E '^Plan:' || true)"
  echo "📋 $SUMMARY"

  # "Plan: X to add, Y to change, Z to destroy." → Z
  TO_DESTROY="$(echo "$SUMMARY" | sed -E 's/.* ([0-9]+) to destroy.*/\1/')"
  if [ -n "$TO_DESTROY" ] && [ "$TO_DESTROY" != "0" ]; then
    terraform -chdir="$D" show -no-color "$PLAN" | grep -E 'must be replaced|will be destroyed' || true
    fail "$dir plan destroys/replaces $TO_DESTROY resource(s). Review it manually: cd terraform/$dir && terraform plan"
  fi

  terraform -chdir="$D" apply -input=false "$PLAN"
  rm -f "$PLAN"

  # refresh the local kubeconfig once the cluster exists
  if [ "$dir" = "4-eks" ]; then
    aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER"
  fi
done

section "Verify"
kubectl get nodes || true
kubectl get pods -n kube-system -l app.kubernetes.io/name=karpenter || true
kubectl get nodepool,ec2nodeclass || true
kubectl get pods -n argocd || true
kubectl get pods -n external-secrets || true
# ArgoCD ECR repository Secret: should be SecretSynced / True
kubectl get externalsecret -n argocd || true
# the root app (voting-apps) creates the child Applications; charts appear after the first Jenkins build
kubectl get applications -n argocd || true

section "Done"
echo "✅ Everything is up."
echo "Jenkins instance id:"
aws ec2 describe-instances --region "$REGION" \
  --filters "Name=tag:Name,Values=alpenglow-jenkins" "Name=instance-state-name,Values=running" \
  --query "Reservations[].Instances[].InstanceId" --output text
