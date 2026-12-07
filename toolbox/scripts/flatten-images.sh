#!/usr/bin/bash
set -eu

# Packer's qemu builder uses a backing file (use_backing_file=true) for fast local builds -
# the resulting qcow2 only holds the diff against a cache file in /root/.cache/packer, so it
# needs flattening into a standalone qcow2 before infra/proxmox's proxmox_virtual_environment_file
# resource can upload it (see vm-template.tf).
#
# Usage: flatten-images.sh [base|k8s|all]   (default: all) - flattens whichever were built

TARGET="${1:-all}"

if [ "$TARGET" = "base" ] || [ "$TARGET" = "all" ]; then
    echo "Flattening debian base image..."
    qemu-img convert -O qcow2 /work/packer/output/debian-base/packer-debian_base /work/packer/output/debian-base/debian_base.qcow2
fi

if [ "$TARGET" = "k8s" ] || [ "$TARGET" = "all" ]; then
    echo "Flattening debian k8s image..."
    qemu-img convert -O qcow2 /work/packer/output/debian-k8s/packer-debian_k8s /work/packer/output/debian-k8s/debian_k8s.qcow2
fi

echo "Done."
