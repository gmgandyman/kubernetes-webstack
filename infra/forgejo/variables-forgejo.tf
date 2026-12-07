variable "forgejo_vm_id" {
  type    = number
  default = null
}

variable "forgejo_ip_cidr" {
  description = "e.g. 192.168.1.12/24"
  type        = string
}

variable "forgejo_cores" {
  default = 1
}

# in MB
variable "forgejo_memory" {
  default = 2 * 1024
}

# in GB
variable "forgejo_disk_size" {
  default = 16
}

# The template is built and owned by infra/proxmox - this must match its template_vm_id
variable "template_vm_id" {
  type    = number
  default = 9000
}