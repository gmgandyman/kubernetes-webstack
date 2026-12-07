# Kubernetes Cluster on Proxmox
This project uses packer, open tofu, and Ansible in order to provision 3 VMs on a Proxmox
hypervisor, and install a Kubernetes cluster across all 3. This is not a k3s, it is a full
k8s installation, though it is only 1 Control Plane + 2 Worker nodes

TL;DR:

```mermaid
flowchart TD
  C[Client] -->|MetalLB ARP/L2 pool| N
  subgraph worker[Worker node - role=app]
    N[Worker node NIC, elected by MetalLB]
    KP[kube-proxy iptables DNAT]
    E[Envoy pod<br/>Gateway web-gateway, port 80]
    NG[nginx pod :8080]
    N --> 
    KP -->
    E -->|HTTPRoute nginx<br/>via Service endpoints| NG
  end
```

## Requirements
- Working Proxmox hypervisor with 4 cores and 100gb free drive space
- Docker desktop/podman
- Proxmox installed on a private network with static 3 open IP address available

### Note on using Podman (rootless)
Podman's rootless setup will have some extra setup that Docker does not require, because
podman runs without requiring root access. If you don't deal with the uid/gid issues first,
toolbox build can fail inside `apt-get` with errors like these:

```
E: setgroups 65534 failed - setgroups (1: Operation not permitted)
E: seteuid 42 failed - seteuid (22: Invalid argument)
W: chown to root:adm of file /var/log/apt/term.log failed - OpenLog (22: Invalid argument)
E: Sub-process /usr/bin/dpkg returned an error code (1)
```

The real reason is that the user podman runs as has no subordinate uid/gid range, so
containers get a user namespace with a single id (0). Then, during a compose build,
`apt`/`dpkg` can't switch to or `chown` anything else. Check with:

```bash
podman machine ssh -- cat /etc/subuid /etc/subgid
```

An empty line is bad. You can fix it with:

```
podman machine ssh -- whoami    # the user to use below, usually "core"

# Linux
sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $USER
# Mac
podman machine ssh -- 'echo "$USER:100000:65536" | sudo tee -a /etc/subuid /etc/subgid && podman system migrate'

podman machine stop && podman machine start
podman machine ssh -- cat /etc/subuid /etc/subgid
```

On a plain Linux host, run `sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $USER`
then `podman system migrate`. See the
[podman rootless tutorial](https://github.com/containers/podman/blob/main/docs/tutorials/rootless_tutorial.md#etcsubuid-and-etcsubgid-configuration)
for details.

`compose run` without `--build` reuses the existing toolbox image, so an old image keeps working
after a Dockerfile change until you rebuild it.

## Provisioning the VMs
1. ```cp toolbox/.env.example toolbox/.env```
2. Fill out the variables, ignore TF_VAR_ssh_public_keys for now
3. ```source load-bash-functions.sh``` then ```start-toolbox```
4. ```cd toolbox/scripts```
5. ```bash generate-keys.sh```
6. Fill out the TF_VAR_ssh_public_keys in .env now
7. ```bash build-images.sh```
8. ```bash flatten-images.sh```
9. ```cd /work/infra/proxmox```
10. ```tofu init```
11. ```tofu apply```

## Kubernetes install
Node prerequisites (swap, sysctl, containerd, kubeadm/kubelet/kubectl) are already baked into
the image with packer. That leaves configuration that occurs at boot/runtime on the
vm
1. ```eval "$(ssh-agent -s)"```
2. ```ssh-add /work/keys/admin/admin-p-384```
3. ```cd /work/ansible```
4. ```ansible-playbook playbooks/k8s-init/main.yml```
6. ```kubectl get nodes -o wide``` should show your control-plane and 2 worker nodes
7. ```curl -sv http://{IP_FROM_YOUR_METALLB_POOL}``` will pull the the static 200 OK page from nginx

## Kubernetes Configuration
- CRI: containerd
- CNI: flannel
- GatewayAPI: Envoy
- External Load Balancer (on-prem only): MetalLB

## Networking
### External Load Balancer (on-prem only)
On prem does not come with an external load balancer. MetalLB handles
this in two modes: l2/ARP reservations or BGP. Given a true isolated
virtual bridge network and a dedicated 802.1Q device, BGP would let
the MetalLB service request/reserve IP addresses. That's a bit heavy
for this project, so it's simple ARP broadcasts and reservations.

### Gateway API
We use Envoy as our Gateway API service in k8s. There are 2 specific
things Envoy does in this project: externalTrafficPolicy = local and
HTTPRoute/TLSRoute (eventually).

#### externalTrafficPolicy: local
By setting this policy, the GatewayAPI service will never advertise
an IP to the MetalLB load balancer unless the Envoy pods are running
on the node. With taints/nodeAffinity configuration, the Envoy
service never runs on a control-plane or storage node, preventing
any east/west traffic across the cluster.

#### HTTPRoute/TLSRoute
Currently, the Nginx reverse proxy only works over HTTPRoute (:80/:8080).
Eventually, this Nginx reverse proxy will serve as a SNI/L4 router
for various web services running their own TLS certificates, and
the GatewayAPI must serve traffic over TLSRoute in order to allow the
Nginx pods to run in SNI/L4 mode.

### k8s services
- MetalLB: external load balancing, ARP broadcast only
  - No service ports
  - Runs as a daemonSet on every node
- GatewayAPI: port 80, port 443 (planned)
  - Taints/nodeAffinity puts them on worker nodes only
  - xternalTrafficPolicy: local enforces that only these nodes
    get elected by MetalLB to answer traffic
- Nginx: port :8080
  - This is a dummy place holder web app for right now

## Build stack
- Packer
- Open Tofu
- Ansible

### Packer
You can target specific build targets with packer
```bash
bash build-images.sh base    # generic Debian image only
bash build-images.sh k8s     # k8s node image only
bash build-images.sh         # both (same as "all")
```

### Why?
Debian does not include qemu-guest-agent in their cloud-init images. This means that the
Proxmox hypervisor will have no idea when a server is up and running, nor can it shut it down
gracefully. Worse, Open Tofu will run for a full 15 minutes after provisioning the VM before
it times out, because it cannot detect the VM booted successfully.

Packer lets us build our own image based on the Debian cloud-init images, with qemu-guest-agent
installed, along with some convenience packages like SSHD and a passwordless sudo capable deploy
user

### Why Open Tofu
Because HashiCorp got weird about Terraform source code and licensing, and Open Tofu will 
still provision our VMs just as well.

### Why Ansible
Kubernetes requires a relatively heavy set of configuration steps directly after open tofu
provisions the cluster nodes (VMs). Initialing kubeadm on the control plane, setting up
the flannel (CNI) manifest, generating the control plane token, and joining the worker nodes
to the control plane are typically done AFTER provisioning. 

Cluster API can handle this for you, but for a simple 3 node k8s cluster, it's overkill. 

Two bash scripts, one that gets called on the control plane, and another that
gets called on each worker node, are another option. This is not as easy as it seems though.
You would have ot ensure the tofu provisioning of the control plane finishes before each worker
node, stores the join token, and then proceeds to provision each worker node, and hands off the token
to node as it completes. Tofu was not designed to do this type of work easily.

Ansible can, so this project uses it. A playbook runs once right after all three nodes are provisioned.
It generates the configuration files, stores the token, copies the token to each worker node as a
variable, and then pulls down the config file to power the user's kubectl calls from the toolbox. 

## TODO
### Forgejo VM
### Flux
### Web app
### Redirect layer
