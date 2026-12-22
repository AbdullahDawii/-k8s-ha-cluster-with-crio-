# Highly Available Kubernetes Cluster with kubeadm and CRI-O

[![ShellCheck](https://github.com/AbdullahDawii/k8s-ha-cluster-crio/actions/workflows/shellcheck.yml/badge.svg)](https://github.com/AbdullahDawii/k8s-ha-cluster-crio/actions/workflows/shellcheck.yml)

Build a **3 control-plane + 2 worker** Kubernetes cluster from scratch on Ubuntu 22.04,
using **kubeadm**, **CRI-O** as the container runtime and **Calico** as the CNI.

## Architecture

```
                 ┌──────────────────────┐
                 │  Load balancer :6443 │   (HAProxy / cloud LB)
                 └──────────┬───────────┘
        ┌───────────────────┼───────────────────┐
  ┌─────▼─────┐       ┌─────▼─────┐       ┌─────▼─────┐
  │ master-1  │       │ master-2  │       │ master-3  │   control plane + etcd
  └───────────┘       └───────────┘       └───────────┘
        ┌───────────────────┴───────────────────┐
  ┌─────▼─────┐                           ┌─────▼─────┐
  │ worker-1  │                           │ worker-2  │
  └───────────┘                           └───────────┘
```

| Component | Version |
|---|---|
| Ubuntu | 22.04 |
| Kubernetes (kubeadm, kubelet, kubectl) | v1.32 |
| CRI-O | v1.32 |
| Calico | v3.29 |

## 1. Prepare every node

`install-node.sh` disables swap, loads `overlay` / `br_netfilter`, sets sysctl,
adds the official `pkgs.k8s.io` and CRI-O repositories, and installs CRI-O + kubeadm.

```bash
sudo ./install-node.sh
```

Open the ports Kubernetes needs (6443, 2379-2380, 10250, 10257, 10259 on control planes; 10250 and 30000-32767 on workers).

## 2. Initialize the first control plane

`LB_ENDPOINT` is the load balancer address in front of all masters.
Pointing it at one master works for a lab, but then that master is a single point of failure.

```bash
sudo kubeadm init \
  --control-plane-endpoint "LB_ENDPOINT:6443" \
  --upload-certs \
  --pod-network-cidr 192.168.0.0/16

mkdir -p $HOME/.kube
sudo cp /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config
```

## 3. Install the CNI (Calico)

```bash
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.29.1/manifests/calico.yaml
```

## 4. Join the other nodes

`kubeadm init` prints two join commands. If they expired:

```bash
# control-plane join (master-2, master-3)
CERT_KEY=$(sudo kubeadm init phase upload-certs --upload-certs | tail -1)
kubeadm token create --print-join-command --certificate-key "$CERT_KEY"

# worker join (worker-1, worker-2)
kubeadm token create --print-join-command
```

Run the printed command with `sudo` on each node.

## 5. Verify

```bash
kubectl get nodes -o wide
kubectl get pods -n kube-system
```

<img width="1632" height="339" alt="kubectl get nodes" src="https://github.com/user-attachments/assets/0956d61c-19c2-49d6-ad07-7ec9cd8e2bde" />

## What I learned

- kubeadm preflight fails without `br_netfilter` and `net.bridge.bridge-nf-call-iptables=1`.
- `--upload-certs` lets new control-plane nodes fetch the cluster certificates securely.
- Real HA needs a load balancer in front of the API servers, not a single master IP.
