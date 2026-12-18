#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 2 || ! "$1" =~ ^[0-9]+[.][0-9]+[.][0-9]+$ || ! "$2" =~ ^[0-9a-f]{40}$ ]]; then
  echo "Usage on EC2: bash -s -- VERSION CHART_COMMIT_SHA" >&2
  exit 2
fi

version=$1
chart_commit=$2
region=eu-north-1
account=$(aws sts get-caller-identity --region "$region" --query Account --output text)
registry="$account.dkr.ecr.$region.amazonaws.com"
secret_name=tasklist-ecr-pull

for component in frontend backend; do
  image_count=$(aws ecr batch-get-image --region "$region" \
    --repository-name "onpk-tasklist-$component" --image-ids "imageTag=$version" \
    --query 'length(images)' --output text)
  if [[ "$image_count" != 1 ]]; then
    echo "ECR image onpk-tasklist-$component:$version is unavailable." >&2
    exit 1
  fi
done

chart_dir=$(mktemp -d)
trap 'rm -rf "$chart_dir"' EXIT
git -C "$chart_dir" init -q
git -C "$chart_dir" fetch --depth 1 https://github.com/Tibi-03/onpk-tasklist.git "$chart_commit"
git -C "$chart_dir" checkout --detach FETCH_HEAD

aws ecr get-authorization-token --region "$region" \
  --query 'authorizationData[0].authorizationToken' --output text |
  python3 -c '
import base64
import json
import sys

registry, name = sys.argv[1:]
token = sys.stdin.read().strip()
if not token or token == "None":
    sys.exit("AWS ECR returned no authorization token")
docker_config = json.dumps({"auths": {registry: {"auth": token}}}).encode()
json.dump({
    "apiVersion": "v1",
    "kind": "Secret",
    "metadata": {"name": name},
    "type": "kubernetes.io/dockerconfigjson",
    "data": {".dockerconfigjson": base64.b64encode(docker_config).decode()},
}, sys.stdout)
' "$registry" "$secret_name" |
  kubectl --context onpk --namespace tasklist apply --server-side -f -

for component in backend frontend; do
  helm upgrade "tasklist-$component" "$chart_dir/charts/$component" \
    --kube-context onpk --namespace tasklist --reuse-values --rollback-on-failure --timeout 5m \
    --set-string "image.repository=$registry/onpk-tasklist-$component" \
    --set-string "image.tag=$version" --set-string "appVersion=$version" \
    --set-string "imagePullSecrets[0].name=$secret_name"
done

kubectl --context onpk --namespace tasklist get deployment frontend tasklist-backend \
  -o custom-columns='DEPLOYMENT:.metadata.name,READY:.status.readyReplicas,IMAGE:.spec.template.spec.containers[0].image'
