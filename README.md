# Three-tier platform on AWS

    Internet -> EC2 :80 -> Traefik ingress -> /    frontend (nginx + React, 2 pods)
                                           -> /api backend (Node, 2 pods) -> db (PostgreSQL, PVC)
    VPC 10.0.0.0/16, 2 public subnets, 1 k3s server + 2 workers
    Push to main: build -> push to GHCR -> terraform apply -> kubectl apply -> verify

## Run locally
`docker compose up --build`, then check http://localhost:3000/api/items.
The UI is at :8080, but its /api calls only work behind the ingress.

## One-time setup
1. Create a private, versioned S3 bucket for Terraform state.
2. In AWS IAM, add GitHub's OIDC provider and a role trusted only by your repo
   (main branch and pull_request), allowed to manage EC2/VPC, read the Ubuntu SSM
   parameter and use the state bucket.
3. `ssh-keygen -t ed25519 -f ci_key -N ''`
4. Create a GitHub token (classic) with only `read:packages`.
5. Add repo secrets: AWS_ROLE_ARN, TF_STATE_BUCKET, SSH_PUBLIC_KEY, SSH_PRIVATE_KEY,
   DB_PASSWORD, GHCR_PAT.
6. Push to main, then open http://<server_ip>/.

## Design choices
- k3s instead of EKS: real Kubernetes on your own EC2 nodes, at lower cost.
- SSH is opened only to the CI runner's IP, then closed. The API port is never public.
- Rolling updates use maxUnavailable 0; a failed rollout is undone.

## Limits (demo, not production)
- HTTP only. Add a domain and cert-manager for TLS.
- local-path storage ties the database to one node. Use EBS CSI or RDS, plus backups.
- One control-plane node.
- Schema SQL and DB_PASSWORD apply only when the volume is first created.
- A rollback does not reverse database changes.
- Commit package-lock.json files and switch to `npm ci`.

## Clean up (these resources cost money)
`cd terraform && terraform init -backend-config=bucket=NAME -backend-config=region=ap-south-1`
then `terraform destroy -var="ssh_public_key=$(cat ../ci_key.pub)"`
