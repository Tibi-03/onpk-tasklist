#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 || ! "$1" =~ ^[0-9]+[.][0-9]+[.][0-9]+$ ]]; then
  echo "Usage: $0 VERSION (for example 1.0.4)" >&2
  exit 2
fi
version=$1
cd "$(dirname "$0")/../.."

region=eu-north-1
cluster=$(terraform -chdir=terraform/eks output -raw cluster_name)
vpc_id=$(terraform -chdir=terraform/eks output -raw vpc_id)
controller_role=$(terraform -chdir=terraform/eks output -raw controller_role_arn)
controller_version=$(terraform -chdir=terraform/eks output -raw controller_version)
controller_account=$(terraform -chdir=terraform/eks output -raw controller_service_account)
operator_cidr=$(terraform -chdir=terraform/eks output -raw operator_cidr)
repositories=$(terraform -chdir=terraform/ecr output -json ecr_repositories)
frontend_image=$(jq -er '.frontend' <<< "$repositories")
backend_image=$(jq -er '.backend' <<< "$repositories")

for image in "$frontend_image" "$backend_image"; do
  aws ecr describe-images --region "$region" \
    --repository-name "${image#*/}" --image-ids "imageTag=$version" >/dev/null
done

export KUBECONFIG="$HOME/.kube/onpk-eks"
aws eks update-kubeconfig --region "$region" --name "$cluster" --alias onpk-eks

helm repo add eks https://aws.github.io/eks-charts --force-update
helm repo update eks
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
  --kube-context onpk-eks --namespace kube-system --version "$controller_version" \
  --set-string clusterName="$cluster" --set-string region="$region" --set-string vpcId="$vpc_id" \
  --set-string serviceAccount.name="$controller_account" \
  --set-string "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn=$controller_role" \
  --wait --timeout 5m

helm upgrade --install tasklist-mongodb ./charts/mongodb \
  --kube-context onpk-eks --namespace tasklist --create-namespace --wait --timeout 5m

helm upgrade --install tasklist-backend ./charts/backend \
  --kube-context onpk-eks --namespace tasklist --wait --timeout 5m \
  --set mongo.secretName=tasklist-mongodb-auth \
  --set-string image.repository="$backend_image" --set-string image.tag="$version" \
  --set-string appVersion="$version"

helm upgrade --install tasklist-frontend ./charts/frontend \
  --kube-context onpk-eks --namespace tasklist --wait --timeout 5m \
  --set service.type=ClusterIP \
  --set-string image.repository="$frontend_image" --set-string image.tag="$version" \
  --set-string appVersion="$version"

kubectl --context onpk-eks apply -f - <<YAML
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: tasklist
  namespace: tasklist
  annotations:
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/healthcheck-path: /healthz
    alb.ingress.kubernetes.io/inbound-cidrs: "$operator_cidr"
spec:
  ingressClassName: alb
  rules:
    - http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: frontend
                port:
                  number: 80
YAML

kubectl --context onpk-eks -n tasklist get ingress tasklist
