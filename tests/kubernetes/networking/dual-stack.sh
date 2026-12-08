#!/usr/bin/env bash
# note: kubernetes/networking/dual-stack.md
# env: kind
# timeout: 1800
# Its own throwaway dual-stack kind cluster: the shared test cluster is IPv4 only.
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/lib/k8s.sh"
source "$NOTES_ROOT/tests/versions.env"

NOTE=kubernetes/networking/dual-stack
cd "$(mktemp -d)"
C=dual
K="A dual-stack cluster with kind"

section "A dual-stack cluster with kind"
note_block "$NOTE" "$K" 1 >kind-dual.yaml
kind_cluster "$C"
kind create cluster --name "$C" --config kind-dual.yaml --image "$KIND_NODE_IMAGE" >/dev/null 2>&1 || { kind_diag; exit 1; }
kubectl config use-context "kind-$C" >/dev/null
kubectl wait --for=condition=Ready nodes --all --timeout=300s >/dev/null
check_output "each node has an IPv4 and an IPv6 pod CIDR (from the note)" '\["10\.244\.[0-9.]+/24","fd00:10:244:[0-9a-f:]*/64"\]' \
  bash -c "$(note_block "$NOTE" "$K" 2 | sed 1d)"

section "Pods"
kubectl run web --image=nginx:1.29 --labels=app=web >/dev/null
kubectl wait --for=condition=Ready pod/web --timeout=180s >/dev/null
check_output "status.podIPs lists both families (from the note)" '^\[\{"ip":"10\.244\.[0-9.]+"\},\{"ip":"fd00:10:244:[0-9a-f:]+"\}\]$' \
  bash -c "$(note_block "$NOTE" "## Pods" 1)"

section "Services: ipFamilyPolicy and ipFamilies"
note_block "$NOTE" "ipFamilyPolicy and ipFamilies" 1 | kubectl apply -f - >/dev/null
check_output "the Service has two ClusterIPs, IPv6 first (from the note)" '^\["fd00:10:96::[0-9a-f:]+","10\.96\.[0-9.]+"\]$' \
  bash -c "$(note_block "$NOTE" "ipFamilyPolicy and ipFamilies" 2)"
ip6=$(kubectl get svc web -o jsonpath='{.spec.clusterIPs[0]}')
ip4=$(kubectl get svc web -o jsonpath='{.spec.clusterIPs[1]}')
pod6=$(kubectl get pod web -o jsonpath='{.status.podIPs[1].ip}')
kubectl run client --image=busybox:1.37 --restart=Never -- sleep 3600 >/dev/null
kubectl wait --for=condition=Ready pod/client --timeout=180s >/dev/null
for target in "[$ip6]" "$ip4" "[$pod6]"; do
  check "client reaches nginx at $target" retry 20 kubectl exec client -- wget -q -O /dev/null -T 3 "http://$target/"
done
check_output "DNS returns an AAAA record for the IPv6 ClusterIP" "$ip6" \
  retry_out 20 kubectl exec client -- nslookup -type=AAAA web.default.svc.cluster.local
check_output "DNS returns an A record for the IPv4 ClusterIP" "$ip4" \
  retry_out 20 kubectl exec client -- nslookup -type=A web.default.svc.cluster.local
check_output "one EndpointSlice per family" '^IPv4 IPv6$|^IPv6 IPv4$' bash -c \
  "kubectl get endpointslices -l kubernetes.io/service-name=web -o jsonpath='{.items[*].addressType}'"
kubectl create service clusterip single --tcp=80:80 >/dev/null
check_output "a new Service is SingleStack, of the primary family (IPv4)" '^\["10\.96\.[0-9.]+"\]$' \
  kubectl get svc single -o jsonpath='{.spec.clusterIPs}'
check "SingleStack can move to PreferDualStack" kubectl patch svc single -p '{"spec":{"ipFamilyPolicy":"PreferDualStack"}}'
check_output "and gets a second ClusterIP" '^\["10\.96\.[0-9.]+","fd00:10:96::[0-9a-f:]+"\]$' \
  kubectl get svc single -o jsonpath='{.spec.clusterIPs}'
check_fails "the primary family cannot change" kubectl patch svc single -p '{"spec":{"ipFamilies":["IPv6","IPv4"]}}'

section "NetworkPolicy"
{
  printf 'apiVersion: networking.k8s.io/v1\nkind: NetworkPolicy\nmetadata:\n  name: egress-all\nspec:\n  podSelector: {}\n  policyTypes: [Egress]\n'
  note_block "$NOTE" "## NetworkPolicy" 1 | sed 's/^/  /'
} >np.yaml
check "the egress rule with 0.0.0.0/0 and ::/0 is accepted" kubectl apply --dry-run=server -f np.yaml
