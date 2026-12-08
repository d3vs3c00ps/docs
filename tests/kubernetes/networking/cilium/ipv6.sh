#!/usr/bin/env bash
# note: kubernetes/networking/cilium/ipv6.md
# env: kind
# timeout: 2400
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/lib/k8s.sh"
source "$NOTES_ROOT/tests/kubernetes/networking/cilium/cilium-lib.bash"

NOTE=kubernetes/networking/cilium/ipv6
cd "$(mktemp -d)"
C=cil-ipv6
D="Dual-stack on a cluster that already has IPv6 ranges"
chart=(oci://quay.io/cilium/charts/cilium --version "$CILIUM_VERSION" --namespace kube-system)

section "Values rendered with helm template"
note_block "$NOTE" "Dual-stack with Cilium's own pools" 1 >pools.yaml
note_block "$NOTE" "Routing: tunnel or native" 1 >native.yaml
note_block "$NOTE" "IPv6-only clusters" 1 >v6only.yaml
check_output "the cluster-pool values render the note's IPv6 pool" 'cluster-pool-ipv6-cidr: "?fd3c:91e2:4b07:8000::/104' \
  helm template cilium "${chart[@]}" -f pools.yaml
check_output "the native routing values render" 'ipv6-native-routing-cidr: "?fd3c:91e2:4b07:8000::/104' \
  helm template cilium "${chart[@]}" -f pools.yaml -f native.yaml
check_output "the IPv6-only values turn IPv4 off" 'enable-ipv4: "false"' \
  helm template cilium "${chart[@]}" -f v6only.yaml

section "$D"
note_block "$NOTE" "$D" 1 >cilium-dual.yaml
assert_match "the note installs the pinned chart" "--version $CILIUM_VERSION" "$(note_block "$NOTE" "$D" 2)"
KIND_IP_FAMILY=dual cilium_cluster "$C" 1 -f "$PWD/cilium-dual.yaml"
kubectl config use-context "kind-$C" >/dev/null
kubectl create deployment web --image=nginx:1.29 --replicas=2 >/dev/null
kubectl rollout status deployment/web --timeout=180s >/dev/null
check_output "pods get an IPv4 and an IPv6 address" '^10\.244\.[0-9.]+ fd00:10:244:[0-9a-f:]+$' \
  kubectl get pod -l app=web -o jsonpath='{.items[0].status.podIPs[0].ip} {.items[0].status.podIPs[1].ip}'
kubectl expose deployment web --port 80 --type ClusterIP >/dev/null
kubectl patch svc web -p '{"spec":{"ipFamilyPolicy":"RequireDualStack"}}' >/dev/null
svc6=$(kubectl get svc web -o jsonpath='{.spec.clusterIPs[1]}')
kubectl run client --image=busybox:1.37 --restart=Never -- sleep 3600 >/dev/null
kubectl wait --for=condition=Ready pod/client --timeout=180s >/dev/null
for pod6 in $(kubectl get pod -l app=web -o jsonpath='{.items[*].status.podIPs[1].ip}'); do
  check "IPv6 pod-to-pod: client reaches $pod6" retry 20 kubectl exec client -- wget -q -O /dev/null -T 3 "http://[$pod6]/"
done
check "IPv6 Service traffic through Cilium: client reaches [$svc6]" \
  retry 20 kubectl exec client -- wget -q -O /dev/null -T 3 "http://[$svc6]/"

section "Check the IPv6 state"
out=$(bash -c "$(note_block "$NOTE" "Check the IPv6 state" 1)" 2>&1) || true
assert_match "cilium-dbg status shows an IPv6 allocation block" 'IPv6: [0-9]+/[0-9]+ allocated from fd00:10:244:' "$out"
assert_match "endpoint list has an IPv6 column with pod addresses" 'fd00:10:244:[0-9a-f:]+' "$(sed -n '/ENDPOINT/,$p' <<<"$out")"
