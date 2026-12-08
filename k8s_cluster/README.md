# Kubernetes Cluster on AWS EC2

This installer creates a self-managed Kubernetes cluster on fresh Ubuntu EC2
instances: one control plane and one or more workers. It does not create EC2
instances, configure AWS networking, or provide a highly available control
plane. End-to-end deployment on EC2 has not been verified.

## Installed Tools

| Tool | Purpose |
| --- | --- |
| kubeadm | Initializes the control plane and joins workers to the cluster. |
| kubelet | Runs on each node and manages its pods and containers. |
| kubectl | Sends commands to the Kubernetes API to manage the cluster. |
| containerd | Runs containers using the Kubernetes Container Runtime Interface (CRI). |
| Calico 3.33.1 and Tigera operator | Provide pod networking using VXLAN and manage Calico components. Installed on the cluster from the control plane. |

The installer also installs `ca-certificates`, `curl`, and `gpg` as needed for
the package repository and downloads. It configures the `overlay` and
`br_netfilter` kernel modules and networking sysctls. Kubernetes packages are
held to prevent automatic version changes. Python 3 is required on every node;
`iproute2` is additionally required on the control plane.

## Before You Start

- Use fresh, systemd-based Ubuntu EC2 instances with sudo access, network
  connectivity to Ubuntu and Kubernetes package repositories and Kubernetes and
  Calico image registries. The control plane needs at least two CPUs.
- Disable swap and make the change persistent on every node before installation.
- Select the same Kubernetes minor and exact package version on every node.
  The installer offers Kubernetes 1.35, 1.36, and 1.37.
- Choose non-overlapping IPv4 ranges for the VPC, pods, and services. The
  defaults are `10.244.0.0/16` for pods and `10.96.0.0/12` for services. Also
  check peered VPCs, VPNs, and on-premises networks; the installer cannot check
  those for you.
- Configure EC2 security groups and routes before setup: allow TCP `6443` from
  cluster nodes to the control plane, TCP `10250` from the control plane to
  nodes, and UDP `4789` between nodes for Calico VXLAN. Restrict access to
  trusted cluster security groups or private CIDRs. Workloads may need
  additional rules.
- Existing Kubernetes state is rejected. An existing containerd configuration is
  not overwritten and must already have CRI enabled and systemd cgroups
  configured. The installer does not reset or automatically uninstall a cluster.

## Set Up the Control Plane

From the repository directory on the control-plane instance, run as a regular
user (the script uses `sudo` when needed):

```bash
bash k8s_cluster/install_cluster.sh
```

Alternatively, run `bash install.sh` and choose option `33`. Select
**Control plane**, choose a Kubernetes minor version, and enter the VPC, pod,
and service CIDRs and the instance's private IPv4 address. Confirm the host
changes, then select an available Kubernetes package version. Record the exact
version for the workers.

The installer initializes the control plane, submits the Calico installation,
and creates a separate kubeconfig. In the control-plane shell, run:

```bash
export KUBECONFIG="$HOME/.kube/devops-tools-admin.conf"
/usr/bin/kubectl get nodes
/usr/bin/kubectl get tigerastatus
/usr/bin/kubectl get pods -A
```

Calico and node readiness can take time after installation. Keep the kubeconfig
private: it provides administrative access to the cluster.

## Join Workers

On the control plane, generate a join command:

```bash
sudo kubeadm token create --print-join-command
```

The command contains a secret token. Transfer it securely to each worker; do not
paste it into chat or public logs. Tokens are time-limited, so generate a new
command if necessary.

On each fresh worker, run `bash k8s_cluster/install_cluster.sh`, select
**Worker**, and choose the same Kubernetes minor and exact package version as
the control plane. After the host is prepared, paste the complete join command
into the hidden prompt. The installer validates the private endpoint and passes
the token to kubeadm in a temporary private file.

On the control plane, check that each worker becomes `Ready`:

```bash
/usr/bin/kubectl get nodes -o wide
```

## Use the Cluster

After at least one worker is ready, create a sample deployment and an internal
service from the control plane:

```bash
/usr/bin/kubectl create deployment nginx --image=nginx:stable
/usr/bin/kubectl expose deployment nginx --port=80 --type=ClusterIP
/usr/bin/kubectl rollout status deployment/nginx
/usr/bin/kubectl get deployments,pods,services -o wide
```

To access the service locally, run the following command and leave it running:

```bash
/usr/bin/kubectl port-forward service/nginx 8080:80
```

In another shell on the control plane, run `curl http://127.0.0.1:8080`.
Stop port forwarding with Ctrl+C. A `ClusterIP` service is internal; this setup
does not install an ingress controller or automatically configure an AWS load
balancer. Remove the sample resources when finished:

```bash
/usr/bin/kubectl delete service nginx
/usr/bin/kubectl delete deployment nginx
```
