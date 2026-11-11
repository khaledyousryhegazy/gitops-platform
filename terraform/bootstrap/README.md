# Terraform Bootstrap: Cluster Add-ons

This Terraform root installs Argo CD, the AWS Load Balancer Controller,
External Secrets Operator, and kube-prometheus-stack (Prometheus, Grafana,
Alertmanager, and Kubernetes exporters) into an existing EKS cluster.

## Prerequisites

- `terraform/environments/dev` has already created the EKS cluster.
- AWS credentials can describe the cluster, and the identity used by
  `aws eks get-token` has Kubernetes access.
- AWS CLI and Terraform are installed and available on `PATH`.

## Apply

From this directory, use the current dev cluster values (change them for another
environment):

```bash
terraform init -backend-config=backend.hcl
terraform plan -var='region=us-east-1' -var='cluster_name=gitops-k8s-cluster'
terraform apply -var='region=us-east-1' -var='cluster_name=gitops-k8s-cluster'
```

The Helm chart versions are pinned in `variables.tf` for deliberate upgrades.
The kube-prometheus-stack chart installs Prometheus and Grafana together,
stores their data on EBS `gp3` volumes, retains seven days of Prometheus data,
and keeps web services internal to the cluster. EKS control-plane components
that are not exposed as in-cluster scrape targets are disabled.

## State and ordering

This is a separate Terraform root with its own S3 state key. Never reuse the
dev infrastructure state's key. Do not run this before the EKS cluster exists.
Apply `terraform/environments/dev` first so the controller IAM role,
Pod Identity association, and Pod Identity Agent add-on exist.

Install this stack before syncing the application chart, which creates a
ServiceMonitor custom resource for backend metrics. If Argo CD syncs the app
before the Prometheus Operator CRD is installed, sync will retry after the
bootstrap apply completes. The Helm provider reads the existing cluster; this
root does not create or modify the cluster itself.

## Access

- Argo CD remains `ClusterIP`. Run
  `kubectl port-forward -n argocd svc/argocd-server 8080:443` and open
  `https://localhost:8080`. Retrieve its initial admin password with
  `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo`
  and change it after signing in.
- Grafana: run
  `kubectl port-forward -n monitoring svc/kube-prometheus-stack-grafana 3000:80`
  and open `http://localhost:3000` (username `admin`). Retrieve the generated
  password with `terraform output -raw grafana_admin_password` and store it in a
  password manager.
- Prometheus: run
  `kubectl port-forward -n monitoring svc/kube-prometheus-stack-prometheus 9090:9090`
  and open `http://localhost:9090`.

Terraform state contains Grafana's generated password. Protect the encrypted,
access-controlled S3 backend accordingly. Prometheus scrapes backend request and
process metrics through a ServiceMonitor. The app chart adds alerts for a
missing backend target and a sustained HTTP 5xx rate above 5%. The app image
must be rebuilt and deployed by the existing CI workflow for `/metrics` to run.
Alertmanager is installed and the rules evaluate, but notification delivery
requires configuring a receiver such as email, Slack, or PagerDuty.
