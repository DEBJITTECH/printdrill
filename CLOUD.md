# Optional AWS extension

The local lab is complete without AWS. The Terraform template is an untested starting point. It creates billable resources, including an EKS control plane, two EC2 nodes, a NAT gateway, networking and an ECR repository. Even an idle cluster costs money. [EKS pricing](https://aws.amazon.com/eks/pricing/) · [VPC pricing](https://aws.amazon.com/vpc/pricing/) · [AWS calculator](https://calculator.aws/). Set a budget notification first. It does not cap spending. Use a temporary training account, never your employer's environment.

## 1. Review before spending

Install Terraform 1.6+, AWS CLI v2 and kubectl compatible with your chosen [EKS version](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html). Use an AWS SSO profile with approved lab permissions. Defaults are Mumbai, Kubernetes 1.36, two private subnets and one shared NAT gateway. Confirm version and instance availability in your region. The creating identity gets cluster admin. Use your own public IPv4 with /32 for the API endpoint. Keep local state protected and backed up until destruction. Use an encrypted remote backend with locking for teams.

```powershell
aws sts get-caller-identity
Set-Location infra
terraform init
terraform fmt
terraform validate
$env:TF_VAR_admin_cidr = "YOUR_PUBLIC_IPV4/32"
terraform plan -out=lab.tfplan
terraform show lab.tfplan
```

Stop here for a plan-only exercise. Inspect IAM grants, routing, resources and price estimates. Keep the plan private. The node group has upper and lower bounds. Automatic node scaling requires a separate autoscaler.

## 2. Optional paid deployment

Only when ready to pay and clean up, run the following in the same shell. A unique kubeconfig alias helps prevent accidental local changes.

```powershell
terraform apply lab.tfplan
$repo = terraform output -raw registry
aws eks update-kubeconfig --name printdrill --region ap-south-1 --alias printdrill-aws
kubectl --context printdrill-aws get nodes
Set-Location ..
$tag = git rev-parse --short=12 HEAD
aws ecr get-login-password --region ap-south-1 | docker login --username AWS --password-stdin ($repo.Split('/')[0])
docker build --platform linux/amd64 -t "${repo}:$tag" .
docker push "${repo}:$tag"
kubectl --context printdrill-aws create namespace printdrill
```

Use a separate managed MongoDB training database with TLS, a database user restricted to printdrill and network access restricted to your NAT egress IP. Never reuse the unauthenticated local Mongo manifest in AWS. Use AWS Secrets Manager with [External Secrets Operator](https://external-secrets.io/latest/provider/aws-secrets-manager/) and a workload identity limited to reading this one secret. Map its connection string to Secret database, key uri, in namespace printdrill. Check that it exists with kubectl get secret database -n printdrill without displaying values.

Copy k8s to a separate cloud folder. Change newName to the ECR repository URL and newTag to the quoted commit tag. Verify the node role can pull ECR images.

```powershell
kubectl --context printdrill-aws -n printdrill apply -k cloud
kubectl --context printdrill-aws -n printdrill rollout status deploy/api
kubectl --context printdrill-aws -n printdrill port-forward svc/api 8082:8080
```

Use http://127.0.0.1:8082 and check the desk and worker logs. For GitOps, install Argo CD on that cluster, point its Application to the committed cloud folder and inspect the diff before syncing. Avoid managing the same deployment simultaneously from two pipelines.

## 3. Advanced learning tasks

- **Ingress and TLS** — keep the service private. On a disposable private network, install [Traefik](https://doc.traefik.io/traefik/providers/kubernetes-ingress/) and [cert-manager](https://cert-manager.io/docs/). Route a private hostname to api port 8080. Issue a test certificate with a lab issuer. Verify the certificate and redirect. Do not expose the desk publicly without authentication, quotas, rate limits and restricting metrics access.
- **Identity** — add Google OAuth or another OIDC provider. Derive job owner IDs from verified sessions. Test that two accounts cannot read each other's tickets. Store client secrets outside Git.
- **Security** — add network policies using a policy-enabled CNI, allow DNS, API-to-database access, worker-to-database access and monitoring scrapes. Move non-sensitive configuration such as worker delay into a ConfigMap after teaching app.py to read it.
- **Backups** — take a database snapshot, restore into an isolated database and compare job IDs. Document recovery time. Practise this with synthetic jobs only.

## 4. Clean up the same day

Check your AWS account and context again. Disable GitOps reconciliation for this lab, remove any lab Ingress or LoadBalancer resources first, wait for their AWS resources to disappear, then remove the disposable namespace and any lab add-ons. Back up any data you need. Empty the printdrill ECR repository only if you intend to discard those lab images. Terraform will refuse to delete a nonempty registry. In infra run `terraform plan -destroy`, inspect every deletion and run `terraform destroy` only for the dedicated lab state. Verify EKS, EC2, NAT, elastic IPs, disks, logs, load balancers and registry resources in the AWS console. Delete separately created lab database, snapshots and secret resources when no longer needed. Switch back to your local kubectl context. Check billing again later.
