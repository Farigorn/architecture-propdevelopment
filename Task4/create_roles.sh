#!/usr/bin/env bash
set -e

kubectl apply -f roles_cluster.yaml

kubectl get clusterroles | grep -E 'viewer|operator'