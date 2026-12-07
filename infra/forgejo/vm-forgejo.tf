resource "proxmox_virtual_environment_vm" "forgejo" {
  name      = "forgejo"
  node_name = var.node_name
  vm_id     = var.forgejo_vm_id

  # The template itself lives in infra/proxmox's state, so clone it by id
  clone {
    vm_id = var.template_vm_id
    full  = true
  }

  cpu    { cores = var.forgejo_cores }
  memory { dedicated = var.forgejo_memory }

  disk {
    datastore_id = var.disk_storage
    interface    = "scsi0"
    size         = var.forgejo_disk_size
  }

  network_device {
    bridge  = var.network_bridge
    vlan_id = var.network_vlan_id
  }

  initialization {
    datastore_id = var.disk_storage
    interface    = "ide2"

    ip_config {
      ipv4 {
        address = var.forgejo_ip_cidr
        gateway = var.gateway_ip
      }
    }

    dns {
      servers = [var.dns_server]
    }

    user_account {
      username = var.vm_default_username
      keys     = var.ssh_public_keys
    }
  }

  agent { enabled = true }   # safe because the template has qemu-guest-agent baked in and enabled - see infra/proxmox/vm-template.tf

  # Debian cloud images assume a serial console; VNC/std display has no
  # scrollback, so use serial for a real terminal (scrollback + `qm terminal`).
  serial_device {}
  vga {
    type = "serial0"
  }

  # A git repository should not be removed on a whim
  lifecycle {
    prevent_destroy = true
  }
}
