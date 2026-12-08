---
title: IPv6 and dual-stack Kubernetes
description: Running a cluster on IPv4, IPv6 or both — the pod and service CIDRs, ipFamilyPolicy and ipFamilies on Services, pod IPs in each family, a dual-stack kind cluster, and what breaks when IPv6 is the primary family
tags: [kubernetes, networking, ipv6, dual-stack]
type: howto
status: complete
---

# IPv6 and dual-stack Kubernetes

A cluster runs in one of three modes. The mode is set when the cluster is created: pod
and service address ranges are hard to change later.

| Mode | Pods get | Services get | Use |
| --- | --- | --- | --- |
| IPv4 single-stack | one IPv4 | one IPv4 ClusterIP | the default |
| IPv6 single-stack | one IPv6 | one IPv6 ClusterIP | new clusters short of IPv4; needs NAT64/DNS64 for IPv4-only destinations |
| **dual-stack** (GA since 1.23) | one IPv4 **and** one IPv6 | one or two ClusterIPs, chosen per Service | most clusters that need IPv6 |

For IPv6 itself (addresses, NDP, routing), start with [[networking/ipv6/introduction]].

## What must be set

Every component that hands out addresses needs both ranges, as a comma-separated pair.
The **first** family listed is the cluster's primary family.

| Component | Flag | Example |
| --- | --- | --- |
| kube-apiserver | `--service-cluster-ip-range` | `10.96.0.0/16,fd3c:91e2:4b07:96::/112` |
| kube-controller-manager | `--cluster-cidr` | `10.244.0.0/16,fd3c:91e2:4b07:8000::/56` |
| kube-controller-manager | `--node-cidr-mask-size-ipv6` | `64` (one /64 per node) |
| kubelet | `--node-ip` | `192.0.2.10,2001:db8:1:1::10`, on hosts with several addresses |
| the CNI plugin | its own setting | Calico, Cilium, Flannel and kindnet all support dual-stack. Cilium: [[kubernetes/networking/cilium/ipv6]] |

kubeadm takes the same values in its config (`networking.podSubnet` and
`networking.serviceSubnet`, each with two CIDRs). A /112 is a common size for the IPv6
service range.

Use your own **random ULA** prefix (see [[networking/ipv6/addressing-and-subnets]]), or
global addresses if pods must be reachable from outside without NAT. Do not keep the
`fd00:...` defaults of examples: two clusters with the same ULA cannot be connected
later.

Nodes also need IPv6: an address and a default route, or pods cannot reach the IPv6
Internet.

## A dual-stack cluster with kind

kind creates a dual-stack cluster with one setting. Its defaults are
`10.244.0.0/16,fd00:10:244::/56` for pods and `10.96.0.0/16,fd00:10:96::/112` for
Services.

```yaml
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
networking:
  ipFamily: dual
```

```bash
kind create cluster --name dual --config kind-dual.yaml
kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.podCIDRs}{"\n"}{end}'
```

Each node gets two pod CIDRs, one per family. `ipFamily: ipv6` builds an IPv6-only
cluster instead.

## Pods

A pod gets one address per family. `status.podIP` is the primary one; `status.podIPs`
lists both:

```bash
kubectl get pod web -o jsonpath='{.status.podIPs}'
```

```text
[{"ip":"10.244.1.5"},{"ip":"fd00:10:244:1::5"}]
```

Probes, `kubectl port-forward` and `kubectl logs` use the primary address. Applications
read their own addresses through the Downward API (`status.podIPs`).

## Services: ipFamilyPolicy and ipFamilies

Each Service chooses its families. Two fields decide:

| `ipFamilyPolicy` | Result |
| --- | --- |
| `SingleStack` (the default) | one ClusterIP, of the cluster's primary family, or of the family in `ipFamilies` |
| `PreferDualStack` | two ClusterIPs on a dual-stack cluster, one on a single-stack cluster |
| `RequireDualStack` | two ClusterIPs; refused on a single-stack cluster |

`ipFamilies` lists the families in order. The first is the Service's primary family,
the one in `spec.clusterIP`. All addresses are in `spec.clusterIPs`.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: web
spec:
  ipFamilyPolicy: RequireDualStack
  ipFamilies: [IPv6, IPv4]
  selector:
    app: web
  ports:
    - port: 80
```

```bash
kubectl get svc web -o jsonpath='{.spec.clusterIPs}'
```

```text
["fd00:10:96::c4a1","10.96.183.20"]
```

Rules worth knowing:

- An existing Service can move from `SingleStack` to `PreferDualStack` or
  `RequireDualStack` (it gets a second ClusterIP), and back. Its **primary** family cannot
  change: delete and re-create the Service.
- DNS returns an `A` record for the IPv4 ClusterIP and an `AAAA` record for the IPv6 one.
  A headless Service returns the pod addresses of each family.
- EndpointSlices are per family: each dual-stack Service has an `IPv4` slice and an
  `IPv6` slice (`addressType`).
- A `LoadBalancer` Service gets addresses of both families only if the load balancer
  implementation supports it (MetalLB, cloud-provider-kind and the major clouds do).

## NetworkPolicy

`ipBlock` takes IPv6 CIDRs. A policy that allows `0.0.0.0/0` allows only IPv4: add
`::/0` too, or IPv6 egress stays blocked.

```yaml
egress:
  - to:
      - ipBlock:
          cidr: 0.0.0.0/0
      - ipBlock:
          cidr: ::/0
```

## What breaks

| Problem | Why | Fix |
| --- | --- | --- |
| app works through the IPv4 ClusterIP, not the IPv6 one | the process listens on `0.0.0.0` | listen on `::` (both families) |
| readiness probe fails on an IPv6-primary cluster | probes go to the primary (IPv6) pod IP | same: listen on `::` |
| pods cannot reach IPv6 hosts outside | nodes have no IPv6 route, or the CNI does not masquerade IPv6 | give nodes IPv6; turn on IPv6 masquerade in the CNI, or route the pod prefix |
| IPv4-only external APIs fail on an IPv6-only cluster | no IPv4 path | NAT64/DNS64 at the edge ([[networking/ipv6/transition]]) |
| a node loses its IPv6 default route | the node forwards, so it ignores RAs | `accept_ra=2` on the uplink ([[networking/ipv6/troubleshooting]]) |
| egress NetworkPolicy blocks IPv6 | only `0.0.0.0/0` allowed | add `::/0` |

## Where next

- [[kubernetes/networking/cilium/ipv6]] — the same with Cilium as the CNI.
- [[kubernetes/networking/service-types]] — Service types in general.
- [[networking/ipv6/tips]] — the IPv6 cheat sheet.

<!-- uplink -->
Part of [[kubernetes/networking/index|Networking]].
