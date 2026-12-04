# Week 10 — Deploying PropertyLite with GitHub Actions

## Why OIDC is safer for this workflow

When a push to `main` starts the workflow, GitHub Actions requests a signed
OIDC token. AWS verifies the token and checks that it matches the deployment
role’s trust policy for this repository and branch. AWS then gives the
workflow temporary credentials to push the Docker image to ECR and redeploy
the ECS service.

This avoids storing a long-lived AWS access key in GitHub Secrets. The
workflow gets fresh credentials each time it runs. If those credentials
leak, they can only be used until they expire and within the permissions
granted to the deployment role.