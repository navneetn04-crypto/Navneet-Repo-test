#!/usr/bin/env bash
set -euo pipefail

OWNER="${1:-}"
REPO="${2:-}"

if [[ -z "$OWNER" || -z "$REPO" ]]; then
  echo "Usage: $0 <github-owner> <repository-name>"
  echo "Example: $0 jagpsi frontend-cicd-demo"
  exit 1
fi

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd "${SCRIPT_DIR}/.." && pwd)
TF_DIR="${REPO_ROOT}/terraform"

if [[ ! -f "${TF_DIR}/main.tf" ]]; then
  echo "Terraform folder not found: ${TF_DIR}"
  exit 1
fi

ROLE_ARN=$(terraform -chdir="${TF_DIR}" output -raw github_actions_role_arn)
BUCKET=$(terraform -chdir="${TF_DIR}" output -raw s3_bucket_name)
DIST_ID=$(terraform -chdir="${TF_DIR}" output -raw cloudfront_distribution_id)
SITE_URL=$(terraform -chdir="${TF_DIR}" output -raw cloudfront_url)
AWS_REGION=$(terraform -chdir="${TF_DIR}" console <<< 'var.aws_region' | tr -d '"')

[[ "$ROLE_ARN" == arn:aws:iam::*:role/* ]] || { echo "Invalid role ARN: $ROLE_ARN"; exit 1; }
[[ -n "$BUCKET" ]] || { echo "S3 bucket output is empty"; exit 1; }
[[ -n "$DIST_ID" ]] || { echo "CloudFront distribution output is empty"; exit 1; }
[[ "$SITE_URL" == https://* ]] || { echo "Invalid CloudFront URL: $SITE_URL"; exit 1; }
[[ -n "$AWS_REGION" ]] || { echo "AWS region is empty"; exit 1; }

gh variable set AWS_REGION --repo "${OWNER}/${REPO}" --body "$AWS_REGION"
gh variable set AWS_ROLE_ARN --repo "${OWNER}/${REPO}" --body "$ROLE_ARN"
gh variable set S3_BUCKET --repo "${OWNER}/${REPO}" --body "$BUCKET"
gh variable set CLOUDFRONT_DISTRIBUTION_ID --repo "${OWNER}/${REPO}" --body "$DIST_ID"
gh variable set CLOUDFRONT_URL --repo "${OWNER}/${REPO}" --body "$SITE_URL"

echo
echo "Repository variables configured:"
gh variable list --repo "${OWNER}/${REPO}"
