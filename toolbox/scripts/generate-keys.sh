#!/usr/bin/bash
set -eu

# KEY_DIR comes from toolbox/.env
ssh-keygen -t ecdsa -b 384 -f "$KEY_DIR/admin/admin-p-384" -N "" -C admin-key
