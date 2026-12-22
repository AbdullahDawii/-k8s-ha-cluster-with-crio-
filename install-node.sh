#!/usr/bin/env bash
# Prepare one Ubuntu 22.04 node (control plane or worker) for kubeadm with CRI-O.
# Run as root on every node: sudo ./install-node.sh
set -euo pipefail

K8S_VERSION="${K8S_VERSION:-v1.32}"
CRIO_VERSION="${CRIO_VERSION:-v1.32}"

if [[ $EUID -ne 0 ]]; then
  echo "Run as root (sudo $0)" >&2
  exit 1
fi

echo "==> Disable swap"
swapoff -a
sed -i '/\sswap\s/s/^/#/' /etc/fstab

echo "==> Kernel modules and sysctl"
cat > /etc/modules-load.d/k8s.conf <<MOD
overlay
br_netfilter
MOD
modprobe overlay
modprobe br_netfilter

cat > /etc/sysctl.d/k8s.conf <<SYS
net.bridge.bridge-nf-call-iptables  = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward                 = 1
SYS
sysctl --system >/dev/null

echo "==> Apt repositories (pkgs.k8s.io)"
apt-get update -y
apt-get install -y apt-transport-https ca-certificates curl gpg
install -d -m 755 /etc/apt/keyrings

curl -fsSL "https://pkgs.k8s.io/core:/stable:/${K8S_VERSION}/deb/Release.key" \
  | gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/${K8S_VERSION}/deb/ /" \
  > /etc/apt/sources.list.d/kubernetes.list

curl -fsSL "https://download.opensuse.org/repositories/isv:/cri-o:/stable:/${CRIO_VERSION}/deb/Release.key" \
  | gpg --dearmor --yes -o /etc/apt/keyrings/cri-o-apt-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/cri-o-apt-keyring.gpg] https://download.opensuse.org/repositories/isv:/cri-o:/stable:/${CRIO_VERSION}/deb/ /" \
  > /etc/apt/sources.list.d/cri-o.list

apt-get update -y

echo "==> Install CRI-O and Kubernetes tools"
apt-get install -y cri-o kubelet kubeadm kubectl
apt-mark hold cri-o kubelet kubeadm kubectl

systemctl enable --now crio
systemctl enable --now kubelet

crictl --runtime-endpoint unix:///var/run/crio/crio.sock version
echo "==> Node is ready for 'kubeadm init' or 'kubeadm join'"
