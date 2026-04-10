#!/usr/bin/env bash
set -e

kubectl apply -f roles_binding.yaml

kubectl get clusterrolebindings | grep -E 'viewer-binding|operator-binding'