#!/usr/bin/bash
set -eu

# Usage: build-images.sh [base|k8s|all]   (default: all)
#   base - generic Debian image (sshd, python3, sudo, deploy user), see packer/debian.base.pkr.hcl
#   k8s  - the same plus Kubernetes node prep, see packer/debian.k8s.pkr.hcl
TARGET="${1:-all}"

cd /work

packer init packer/

if [ "$TARGET" = "base" ] || [ "$TARGET" = "all" ]; then
    echo "Building debian base image..."
    packer build -force -only='debian-base.qemu.debian_base' packer/
fi

if [ "$TARGET" = "k8s" ] || [ "$TARGET" = "all" ]; then
    echo "Building debian k8s image..."
    packer build -force -only='debian-k8s.qemu.debian_k8s' packer/
fi

echo "Done."
