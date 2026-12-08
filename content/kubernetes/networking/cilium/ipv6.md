---
title: IPv6 with Cilium
description: Turning on IPv6 in Cilium for dual-stack or IPv6-only clusters — the Helm values, IPAM pools, tunnel or native routing over IPv6, masquerading, NAT46/64, BIG TCP and BGP, and the cilium-dbg commands that show the IPv6 state
tags: [kubernetes, networking, cilium, ipv6, dual-stack]
type: howto
status: complete
---

# IPv6 with Cilium

Cilium handles IPv6 in the same eBPF datapath as IPv4. IPv6 is **off by default**: turn
it on at install time, together with a Kubernetes cluster that has IPv6 pod and service
ranges (see [[kubernetes/networking/dual-stack]]).

For how Cilium works in general, see [[kubernetes/networking/cilium/basics]]; for the
install itself, [[kubernetes/networking/cilium/install]].

## The values that matter

| Value | Default | Meaning |
| --- | --- | --- |
| `ipv4.enabled` | `true` | IPv4 for pods. `false` for an IPv6-only cluster |
| `ipv6.enabled` | `false` | IPv6 for pods |
| `ipam.mode` | `cluster-pool` | who hands out pod addresses (below) |
| `ipam.operator.clusterPoolIPv6PodCIDRList` | `["fd00::/104"]` | IPv6 pool in `cluster-pool` mode |
| `ipam.operator.clusterPoolIPv6MaskSize` | `120` | size of each node's IPv6 block |
| `routingMode` | tunnel | `tunnel` (VXLAN or Geneve) or `native` |
| `underlayProtocol` | `auto` | `ipv4` or `ipv6`: the family of the tunnels between nodes |
| `ipv6NativeRoutingCIDR` | none | in native mode, the pod range that is routed without masquerading |
| `enableIPv6Masquerade` | `true` | pods leave the node with the node's IPv6 address |
| `nat46x64Gateway.enabled` | `false` | NAT46/NAT64 translation of the RFC 6052 prefix |
| `enableIPv6BIGTCP` | `false` | larger GSO/GRO packets over IPv6, for throughput |
| `bgpControlPlane.enabled` | `false` | announce pod and Service prefixes with BGP |

## Dual-stack on a cluster that already has IPv6 ranges

When the cluster has dual-stack pod CIDRs (kubeadm, kind, k3s with both ranges),
`ipam.mode: kubernetes` makes Cilium use each node's `spec.podCIDRs`, so the addresses
match what Kubernetes expects:

```yaml
ipv4:
  enabled: true
ipv6:
  enabled: true
ipam:
  mode: kubernetes
```

```bash
helm install cilium oci://quay.io/cilium/charts/cilium --version 1.20.0 \
  --namespace kube-system -f cilium-dual.yaml
```

Pods then get one address of each family, as with any dual-stack CNI.

## Dual-stack with Cilium's own pools

In `cluster-pool` mode the Cilium operator hands each node a block from its own pool,
whatever the node's `podCIDRs` say. Replace the `fd00::/104` default with your own
random ULA (or global) prefix:

```yaml
ipv6:
  enabled: true
ipam:
  mode: cluster-pool
  operator:
    clusterPoolIPv4PodCIDRList: ["10.244.0.0/16"]
    clusterPoolIPv6PodCIDRList: ["fd3c:91e2:4b07:8000::/104"]
    clusterPoolIPv6MaskSize: 120
```

A /104 split into /120 blocks gives 65,536 nodes of 256 addresses each. Unlike LANs, pod
blocks do not need to be /64: pods get their addresses from Cilium, not from SLAAC.

## Routing: tunnel or native

In the default **tunnel** mode, IPv6 pod traffic is wrapped in VXLAN or Geneve between
nodes. With an IPv4 underlay (`underlayProtocol: ipv4`), the outer packets use the nodes'
IPv4 addresses, so IPv6 pods work even when the node network is IPv4 only.

**Native** routing sends pod packets as they are, so the network between nodes must know
the routes to each node's pod block:

```yaml
routingMode: native
autoDirectNodeRoutes: true          # nodes on one L2 segment install routes to each other
ipv4NativeRoutingCIDR: 10.244.0.0/16
ipv6NativeRoutingCIDR: fd3c:91e2:4b07:8000::/104
```

Across routers, announce the pod blocks with BGP (below) instead of
`autoDirectNodeRoutes`.

## Masquerading or routed pod addresses

By default (`enableIPv6Masquerade: true`) a pod's traffic to outside the cluster leaves
with the **node's** IPv6 address, exactly like IPv4 masquerading. That works with ULA pod
ranges.

With **global** pod addresses you can do better: set `enableIPv6Masquerade: false` and
route the pod prefix to the nodes (BGP, or static routes on the upstream router). Pods are
then reachable end to end, and a firewall, not NAT, decides what may come in. This is the
IPv6 way, but it needs a prefix from your ISP or registry for the pods.

## IPv6-only clusters

Turn IPv4 off in Cilium on an IPv6-only Kubernetes cluster:

```yaml
ipv4:
  enabled: false
ipv6:
  enabled: true
```

Pods then need a way to reach IPv4-only destinations (package mirrors, SaaS APIs):

- NAT64/DNS64 at the network edge, see [[networking/ipv6/transition]];
- or Cilium's own gateway, `nat46x64Gateway.enabled: true`, which translates traffic to
  the RFC 6052 prefix `64:ff9b::/96` on the node. It has extra requirements; check the
  Cilium documentation for your version before you rely on it.

## BIG TCP

`enableIPv6BIGTCP: true` lets the kernel build packets much larger than the MTU before
segmentation (GSO/GRO), which raises throughput between pods. It needs a recent kernel
and NIC driver support; check `cilium-dbg status --verbose` to see whether it is active.

## BGP

The BGP control plane (`bgpControlPlane.enabled: true`) peers each node with your routers
and announces pod blocks, and Service and LoadBalancer addresses, in both families. The
peering is configured with `CiliumBGPClusterConfig` and related resources; IPv6 is one
more `families` entry (`afi: ipv6`, `safi: unicast`) in the advertisement settings.

## Check the IPv6 state

```bash
kubectl -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg status | grep -E 'IPv6|IPAM'
kubectl -n kube-system exec ds/cilium -c cilium-agent -- cilium-dbg endpoint list
```

`cilium-dbg status` shows the IPv6 block the node allocates from. `endpoint list` has an
IPv6 column with each pod's address. From any pod, test both families on their own: an
IPv6 path that is broken stays hidden when clients fall back to IPv4.

> [!note] What the test runs
> The test builds a dual-stack kind cluster with the `ipam.mode: kubernetes` values above,
> checks pod addresses, IPv6 pod-to-pod and Service traffic, and the `cilium-dbg` output.
> The cluster-pool, native routing and IPv6-only values are only rendered with
> `helm template`. NAT46/64, BIG TCP and BGP are not run.

## Where next

- [[kubernetes/networking/dual-stack]] — Services and pods in a dual-stack cluster.
- [[kubernetes/networking/cilium/troubleshooting]] — when Cilium itself misbehaves.
- [[networking/ipv6/routing]] — BGP and routing for IPv6 outside the cluster.

<!-- uplink -->
Part of [[kubernetes/networking/cilium/index|Cilium]].
