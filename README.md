# Simple Frontend CI/CD: GitHub Actions -> AWS

A beginner-friendly classroom demo that deploys a static frontend from GitHub to AWS.

## Architecture

```text
Developer -> git push main -> GitHub Actions -> GitHub OIDC -> AWS IAM Role
                                                        |
                                                        +-> S3 private bucket
                                                        +-> CloudFront invalidation
                                                                  |
                                                                  v
                                                            HTTPS website
```

Terraform creates:

- Private S3 bucket
- S3 encryption and public-access block
- CloudFront distribution + Origin Access Control (OAC)
- S3 policy allowing only the CloudFront distribution to read objects
- GitHub Actions OIDC provider (optional account-level resource)
- IAM deployment role with a repository/branch-scoped trust policy
- Least-privilege S3 and CloudFront deployment permissions

GitHub Actions deploys `frontend/` to S3 and invalidates CloudFront after every push to `main` that changes frontend files.

## Prerequisites

Install and authenticate:

```bash
terraform version
aws --version
git --version
gh --version

aws sts get-caller-identity
gh auth status
```

Create an empty GitHub repository first, for example `frontend-cicd-demo`.

## 1. Get the GitHub owner and repository IDs

For repositories created on current GitHub, the OIDC `sub` claim uses immutable numeric owner/repository IDs.

From the project root:

```bash
./scripts/get-github-ids.sh YOUR_GITHUB_USERNAME frontend-cicd-demo
```

Or run directly:

```bash
OWNER_ID=$(gh api users/YOUR_GITHUB_USERNAME --jq '.id')
REPO_ID=$(gh api repos/YOUR_GITHUB_USERNAME/frontend-cicd-demo --jq '.id')

echo "OWNER_ID=$OWNER_ID"
echo "REPO_ID=$REPO_ID"
```

## 2. Configure Terraform

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars
```

Example:

```hcl
project_name = "frontend-cicd-demo"
aws_region   = "eu-north-1"

github_owner    = "YOUR_GITHUB_USERNAME"
github_owner_id = "YOUR_NUMERIC_OWNER_ID"
github_repo     = "frontend-cicd-demo"
github_repo_id  = "YOUR_NUMERIC_REPOSITORY_ID"
github_branch   = "main"

create_github_oidc_provider = true
manage_github_actions_variables = false
```

If this AWS account already has the GitHub OIDC provider:

```bash
aws iam list-open-id-connect-providers
```

then use:

```hcl
create_github_oidc_provider       = false
existing_github_oidc_provider_arn = "arn:aws:iam::YOUR_ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com"
```

## 3. Create AWS infrastructure

From `terraform/`:

```bash
terraform fmt
terraform init
terraform validate
terraform plan
terraform apply
```

Type `yes` when prompted.

Check outputs:

```bash
terraform output
terraform output -raw github_actions_subject
```

For a current repository the subject should look like:

```text
repo:OWNER@OWNER_ID/REPO@REPO_ID:ref:refs/heads/main
```

## 4. Configure GitHub Actions repository variables

Return to the repository root:

```bash
cd ..
./scripts/configure-github-variables.sh YOUR_GITHUB_USERNAME frontend-cicd-demo
```

This helper deliberately reads Terraform outputs from the correct `terraform/` directory and validates them before writing GitHub variables.

It creates:

```text
AWS_REGION
AWS_ROLE_ARN
S3_BUCKET
CLOUDFRONT_DISTRIBUTION_ID
CLOUDFRONT_URL
```

Verify:

```bash
gh variable list --repo YOUR_GITHUB_USERNAME/frontend-cicd-demo
```

## 5. Push the project to GitHub

If this local folder is not yet connected to GitHub:

```bash
git init
git branch -M main
git remote add origin https://github.com/YOUR_GITHUB_USERNAME/frontend-cicd-demo.git
```

Then:

```bash
git add .
git commit -m "Add frontend CI/CD demo"
git push -u origin main
```

Do not commit `terraform/terraform.tfvars`; it is ignored by `.gitignore`.

## 6. Watch the deployment

```bash
gh run list --repo YOUR_GITHUB_USERNAME/frontend-cicd-demo
```

Then watch the latest run from the GitHub Actions UI or:

```bash
gh run watch --repo YOUR_GITHUB_USERNAME/frontend-cicd-demo
```

Successful stages:

```text
Checkout repository
Validate repository variables
Configure AWS credentials with GitHub OIDC
Show AWS identity
Deploy frontend to S3
Invalidate CloudFront cache
Show website URL
```

## 7. Access the website

From `terraform/`:

```bash
terraform output -raw cloudfront_url
```

Open that HTTPS CloudFront URL in a browser.

Before the first successful deployment the S3 bucket is empty, so CloudFront can return `AccessDenied`. After the workflow uploads `index.html`, the site should load normally.

## 8. Classroom change demo

Edit:

```text
frontend/index.html
```

Change the heading, for example to:

```html
<h1>Frontend CI/CD Demo - Version 2</h1>
```

Then:

```bash
git add frontend/index.html
git commit -m "Change homepage to version 2"
git push origin main
```

Watch GitHub Actions and refresh the same CloudFront URL after the run succeeds.

## Troubleshooting

### `Input required and not supplied: aws-region`

The `AWS_REGION` repository variable is missing. Run the helper script again or set it under GitHub repository Settings -> Secrets and variables -> Actions -> Variables.

### `Source Account ID is needed if the Role Name is provided and not the Role Arn`

`AWS_ROLE_ARN` contains the wrong value. It must look like:

```text
arn:aws:iam::123456789012:role/frontend-cicd-demo-github-deploy
```

Do not use only the role name.

### GitHub variable contains `Warning: No outputs found`

Terraform outputs were read from the wrong folder. Use:

```bash
./scripts/configure-github-variables.sh YOUR_GITHUB_USERNAME frontend-cicd-demo
```

instead of manually capturing outputs from another Terraform project.

### `Not authorized to perform sts:AssumeRoleWithWebIdentity`

Check the IAM trust subject:

```bash
cd terraform
terraform output -raw github_actions_subject
```

It must match the current GitHub OIDC form:

```text
repo:OWNER@OWNER_ID/REPO@REPO_ID:ref:refs/heads/main
```

Also verify the workflow has:

```yaml
permissions:
  contents: read
  id-token: write
```

### CloudFront returns `AccessDenied`

Check whether the bucket is empty:

```bash
BUCKET=$(terraform -chdir=terraform output -raw s3_bucket_name)
aws s3 ls "s3://$BUCKET/"
```

After a successful workflow you should see `index.html`, `style.css`, and `app.js`.

For a one-time smoke test you can manually upload:

```bash
aws s3 sync frontend/ "s3://$BUCKET" --delete
DIST_ID=$(terraform -chdir=terraform output -raw cloudfront_distribution_id)
aws cloudfront create-invalidation --distribution-id "$DIST_ID" --paths "/*"
```

### S3 URL itself returns AccessDenied

Expected. The bucket is private. Use the CloudFront URL.

## Cleanup

Empty/deploy objects are removed automatically because the Terraform bucket uses `force_destroy = true`.

```bash
cd terraform
terraform destroy
```

## Current implementation notes

- GitHub Actions uses `actions/checkout@v7`.
- AWS authentication uses `aws-actions/configure-aws-credentials@v6.3.2` with OIDC.
- No long-lived AWS access key or secret key is stored in GitHub.
- New repositories use an immutable OIDC subject with numeric owner/repository IDs.
