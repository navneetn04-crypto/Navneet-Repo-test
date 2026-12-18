#!/usr/bin/env bash
set -euo pipefail

OWNER="${1:-}"
REPO="${2:-}"

if [[ -z "$OWNER" || -z "$REPO" ]]; then
  echo "Usage: $0 <github-owner> <repository-name>"
  echo "Example: $0 jagpsi frontend-cicd-demo"
  exit 1
fi

OWNER_ID=$(gh api "users/${OWNER}" --jq '.id')
REPO_ID=$(gh api "repos/${OWNER}/${REPO}" --jq '.id')

cat <<OUT
GitHub values for terraform.tfvars:

github_owner    = "${OWNER}"
github_owner_id = "${OWNER_ID}"
github_repo     = "${REPO}"
github_repo_id  = "${REPO_ID}"
github_branch   = "main"

OIDC subject that AWS IAM will trust:
repo:${OWNER}@${OWNER_ID}/${REPO}@${REPO_ID}:ref:refs/heads/main
OUT
