#!/usr/bin/env bash

set -euo pipefail

profile="${MINIKUBE_PROFILE:-minikube}"
if [[ ! "$profile" =~ ^[a-z0-9]([-a-z0-9]*[a-z0-9])?$ ]]; then
  printf 'Invalid Minikube profile name: %s\n' "$profile" >&2
  exit 1
fi

for tool in minikube kubectl git; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf '%s is required. Install it and start Minikube before deployment.\n' "$tool" >&2
    exit 1
  fi
done

if ! api_status="$(minikube -p "$profile" status --format='{{.APIServer}}')" || [[ "$api_status" != Running ]]; then
  printf 'Minikube profile %s is not running. Start it before deployment.\n' "$profile" >&2
  exit 1
fi

context_cluster="$(kubectl config view --context "$profile" --minify -o 'jsonpath={.contexts[0].context.cluster}')"
context_server="$(kubectl config view --context "$profile" --minify -o 'jsonpath={.clusters[0].cluster.server}')"
if [[ "$context_cluster" != "$profile" || -z "$context_server" ]]; then
  printf 'Kubernetes context %s does not point to the matching Minikube profile.\n' "$profile" >&2
  exit 1
fi
kubectl --context "$profile" --request-timeout=15s get namespace >/dev/null

release_tags="$(git ls-remote --tags --refs https://github.com/argoproj/argo-cd.git 'refs/tags/v*')"
mapfile -t versions < <(
  printf '%s\n' "$release_tags" |
    awk '{sub("refs/tags/", "", $2); if ($2 ~ /^v[0-9]+\.[0-9]+\.[0-9]+$/) print $2}' |
    sort -Vr -u |
    awk 'NR <= 8'
)
if ((${#versions[@]} == 0)); then
  printf 'No stable Argo CD versions were found.\n' >&2
  exit 1
fi

printf 'Available Argo CD server versions:\n'
for index in "${!versions[@]}"; do
  printf '%d) %s\n' "$((index + 1))" "${versions[$index]}"
done
if ! read -r -p 'Select a version by number: ' selection; then
  printf '\nNo version selected.\n' >&2
  exit 1
fi
if [[ ! "$selection" =~ ^[1-9][0-9]*$ ]] || (( ${#selection} > 6 )) || ((selection > ${#versions[@]})); then
  printf 'Invalid selection. Choose one of the listed numbers.\n' >&2
  exit 2
fi

version="${versions[$((selection - 1))]}"
manifest_url="https://raw.githubusercontent.com/argoproj/argo-cd/${version}/manifests/install.yaml"
printf '\nDeploy Argo CD %s to Minikube profile/context %s (%s), namespace argocd.\n' \
  "$version" "$profile" "$context_server"
if ! read -r -p 'Apply these Kubernetes resources? [y/N]: ' confirmation; then
  printf '\nDeployment cancelled.\n'
  exit 0
fi
if [[ ! "$confirmation" =~ ^[Yy]([Ee][Ss])?$ ]]; then
  printf 'Deployment cancelled.\n'
  exit 0
fi

namespace="$(kubectl --context "$profile" get namespace argocd --ignore-not-found -o name)"
if [[ -z "$namespace" ]]; then
  kubectl --context "$profile" create namespace argocd
fi
kubectl --context "$profile" apply -n argocd --server-side -f "$manifest_url"
kubectl --context "$profile" -n argocd rollout status deployment/argocd-server --timeout=300s

printf '\nArgo CD %s was deployed to Minikube profile %s.\n' "$version" "$profile"
printf 'Access the UI with: kubectl --context %s -n argocd port-forward svc/argocd-server 8443:443\n' "$profile"
printf 'Then open https://localhost:8443. Retrieve the initial admin password with:\n'
printf '  kubectl --context %s -n argocd get secret argocd-initial-admin-secret -o jsonpath=' "$profile"
printf "'{.data.password}' | base64 --decode; printf '\\\\n'\n"
printf 'Do not share the password.\n'
