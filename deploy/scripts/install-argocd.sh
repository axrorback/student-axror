#!/usr/bin/env bash
# Uy serverda (kubectl va helm ishlaydigan joyda) bir marta ishga tushiring:
#
#   cp deploy/scripts/.env.example deploy/scripts/.env   # qiymatlarni to'ldiring
#   bash deploy/scripts/install-argocd.sh
#
# Nima qiladi:
#   1. (ixtiyoriy) cert-manager + Let's Encrypt ClusterIssuer o'rnatadi
#   2. ArgoCD ni Helm orqali o'rnatadi (NodePort 30080, Nginx: argocd.axror.cloud)
#   3. ArgoCD uchun Authentik SSO client ID/secret ni argocd-secret ga yozadi
#   4. student-axror namespace va student-axror-env Secret ni yaratadi
#   5. ArgoCD Application ni qo'llaydi -> repo avtomatik deploy bo'ladi
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/deploy/scripts/.env}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Topilmadi: $ENV_FILE  (deploy/scripts/.env.example dan nusxa oling)" >&2
  exit 1
fi
set -a; source "$ENV_FILE"; set +a

# k3s'ning kubectl'i KUBECONFIG bo'lmasa /etc/rancher/k3s/k3s.yaml ni o'qiydi (faqat root).
if [[ -z "${KUBECONFIG:-}" && -f "$HOME/.kube/config" ]]; then
  export KUBECONFIG="$HOME/.kube/config"
fi

for bin in kubectl helm; do
  command -v "$bin" >/dev/null || { echo "$bin o'rnatilmagan" >&2; exit 1; }
done

ARGOCD_CHART_VERSION="${ARGOCD_CHART_VERSION:-}"   # bo'sh = eng so'nggi

# 1. cert-manager (ixtiyoriy)
if [[ "${INSTALL_CERT_MANAGER:-false}" == "true" ]]; then
  echo ">> cert-manager o'rnatilmoqda"
  helm repo add jetstack https://charts.jetstack.io >/dev/null
  helm repo update jetstack >/dev/null
  helm upgrade --install cert-manager jetstack/cert-manager \
    --namespace cert-manager --create-namespace \
    --set crds.enabled=true --wait
  ACME_EMAIL="${ACME_EMAIL:?ACME_EMAIL kerak}" envsubst < "$ROOT/deploy/argocd/cluster-issuer.yaml" | kubectl apply -f -
fi

# 2. ArgoCD
echo ">> ArgoCD o'rnatilmoqda"
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null
helm repo update argo >/dev/null
helm upgrade --install argocd argo/argo-cd \
  --namespace argocd --create-namespace \
  ${ARGOCD_CHART_VERSION:+--version "$ARGOCD_CHART_VERSION"} \
  -f "$ROOT/deploy/argocd/values.yaml" \
  ${ARGOCD_OIDC_CLIENT_ID:+-f "$ROOT/deploy/argocd/values-oidc.yaml"} \
  --wait

# 3. ArgoCD uchun Authentik SSO
if [[ -n "${ARGOCD_OIDC_CLIENT_ID:-}" && -n "${ARGOCD_OIDC_CLIENT_SECRET:-}" ]]; then
  echo ">> ArgoCD Authentik SSO sozlanmoqda"
  kubectl -n argocd patch secret argocd-secret --type merge -p "$(cat <<JSON
{"stringData": {
  "oidc.authentik.clientID": "${ARGOCD_OIDC_CLIENT_ID}",
  "oidc.authentik.clientSecret": "${ARGOCD_OIDC_CLIENT_SECRET}"
}}
JSON
)"
  kubectl -n argocd rollout restart deployment argocd-server
fi

if [[ "${ARGOCD_ONLY:-false}" == "true" ]]; then
  echo
  echo "ArgoCD tayyor (ARGOCD_ONLY=true, ilova o'rnatilmadi)."
  echo "  ArgoCD:   https://argocd.axror.cloud  (Nginx -> http://127.0.0.1:30080)"
  echo -n "  admin paroli: "
  kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
  exit 0
fi

# 4. Ilova Secret
echo ">> student-axror-env Secret yaratilmoqda"
kubectl create namespace student-axror --dry-run=client -o yaml | kubectl apply -f -
POSTGRES_PASSWORD="${POSTGRES_PASSWORD:?POSTGRES_PASSWORD kerak}"
kubectl -n student-axror create secret generic student-axror-env \
  --from-literal=SECRET_KEY="${SECRET_KEY:?SECRET_KEY kerak}" \
  --from-literal=POSTGRES_PASSWORD="$POSTGRES_PASSWORD" \
  --from-literal=DATABASE_URL="${DATABASE_URL:-postgres://student_axror:${POSTGRES_PASSWORD}@postgres:5432/student_axror}" \
  --from-literal=OIDC_RP_CLIENT_ID="${OIDC_RP_CLIENT_ID:-}" \
  --from-literal=OIDC_RP_CLIENT_SECRET="${OIDC_RP_CLIENT_SECRET:-}" \
  --from-literal=TELEGRAM_BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}" \
  --from-literal=CLICK_BASE_URL="${CLICK_BASE_URL:-}" \
  --dry-run=client -o yaml | kubectl apply -f -

# 5. ArgoCD Application
echo ">> ArgoCD Application qo'llanmoqda"
kubectl apply -f "$ROOT/deploy/argocd/application.yaml"

echo
echo "Tayyor."
echo "  ArgoCD:   https://argocd.axror.cloud  (Nginx -> http://127.0.0.1:30080)"
echo "  Login:    admin"
echo -n "  Parol:    "
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' 2>/dev/null | base64 -d || echo "(allaqachon o'chirilgan)"
echo
echo "  Holat:    kubectl -n argocd get applications"
