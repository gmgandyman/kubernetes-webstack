# Generic Debian image for anything that just needs to be reachable by OpenTofu + Ansible:
# sshd, python3, sudo, qemu-guest-agent, and the deploy user with the master key. No
# workload-specific software. debian.k8s.pkr.hcl is this plus the Kubernetes node prep.
#
# Same qemu source shape as the k8s build (see the comments there); only the output
# directory differs, so both can be built side by side.
source "qemu" "debian_base" {
    iso_url = "https://cloud.debian.org/images/cloud/trixie/latest/debian-13-generic-amd64.qcow2"

    # "latest" is a rolling pointer, so there's no stable checksum to pin against
    iso_checksum = "none"

    disk_image       = true
    use_backing_file = true
    disk_size        = "10240M"

    output_directory = "${var.output_root}/debian-base"

    # No hardware virtualization available inside the (nested) toolbox container, so this
    # will run under software emulation - slow, but accurate to the real amd64 target
    accelerator = "tcg"

    headless    = true
    ssh_timeout = "2m"

    communicator         = "ssh"
    ssh_username         = "root"
    ssh_private_key_file = var.deploy_private_key_path

    cd_label = "cidata"
    cd_content = {
        "meta-data" = "instance-id: debian-base-packer\nlocal-hostname: debian-base-packer\n"
        "user-data" = templatefile("${abspath(path.root)}/cloud-init/user-data.pkrtpl.hcl", {
            ssh_public_key = trimspace(file(var.public_key_path))
        })
    }

    shutdown_command = "poweroff"
}

locals {
    debian_base_scripts_dir = "${var.scripts_root}/debian.base"
}

build {
    name = "debian-base"
    sources = [
        "source.qemu.debian_base"
    ]

    // Cloud-init's later stages can still be running when Packer first connects, which can
    // drop the SSH session mid-script - wait for it to settle first
    provisioner "shell" {
        # exit 2 = cloud-init finished but a stage hit a recoverable error - tolerate it
        valid_exit_codes = [0, 2]
        inline = [
            "cloud-init status --wait",
            "cloud-init status --long"
        ]
    }

    provisioner "shell" {
        environment_vars = [
            "DEBIAN_FRONTEND=noninteractive"
        ]

        scripts = [
            "${local.debian_base_scripts_dir}/init-apt.sh",
            "${local.debian_base_scripts_dir}/install-base-packages.sh",
            "${local.debian_base_scripts_dir}/install-sshd.sh",
            "${local.debian_base_scripts_dir}/setup-nopasswd-sudo.sh"
        ]
    }

    // Upload the master key's public key to the server, just use tmp for now
    provisioner "file" {
        source      = var.public_key_path
        destination = "/tmp/master_key.pub"
    }

    provisioner "shell" {
        scripts = [
            "${local.debian_base_scripts_dir}/add-deploy-user.sh",
            "${local.debian_base_scripts_dir}/setup-ssh-directory.sh",
            "${local.debian_base_scripts_dir}/cleanup.sh"
        ]
    }
}
