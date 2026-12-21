# Uy serverga deploy: Authentik + ArgoCD

```
GitHub (main) ──push──▶ Actions: test → image ghcr.io → deploy/k8s newTag commit
                                                              │
uy server (k8s) ◀──sync── ArgoCD (argocd.axror.tech) ◀───────┘
```

## 1. Authentik'da ikkita provider yarating

**Applications → Create with Provider → OAuth2/OpenID Connect**

| | student-axror | ArgoCD |
|---|---|---|
| Application slug | `student-axror` | `argocd` |
| Client type | Confidential | Confidential |
| Redirect URI | `https://student.axror.tech/oidc/callback/` | `https://argocd.axror.tech/auth/callback` |
| Signing key | authentik Self-signed Certificate (RS256) | xuddi shunday |

Guruhlar (Directory → Groups):

- `student-axror-teachers`: Django'da `is_staff` (teacher_lessons, admin panel)
- `student-axror-admins`: Django'da `is_superuser`
- `argocd-admins`: ArgoCD'da `role:admin`, qolganlar faqat o'qiy oladi

Ikkala guruhning hech biriga kirmagan foydalanuvchi ilovaga Authentik orqali kira olmaydi.
Talabalar avvalgidek Acharya login bilan kiradi.

## 2. Cloudflare Tunnel

Uy server Cloudflare Tunnel orqali ochiladi, ingress va cert-manager ishlatilmaydi.
Tunnel'da (Zero Trust → Networks → Tunnels → Public hostnames):

| Hostname | Service |
|---|---|
| `argocd.axror.tech` | `http://localhost:30080` (argocd-server NodePort) |
| `student.axror.tech` | `http://localhost:30081` (ilova NodePort) |

`student.axror.tech` hozir Heroku'ga yo'naltirilgan: yangi server tayyor bo'lgandan keyin o'zgartiring.

## 3. Serverda o'rnatish

80-port band (plane), shuning uchun k3s traefik'siz o'rnatiladi:

```bash
curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="--disable traefik" sh -
mkdir -p ~/.kube && sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config && sudo chown $USER ~/.kube/config
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

git clone https://github.com/axrorback/student-axror.git && cd student-axror
cp deploy/scripts/.env.example deploy/scripts/.env   # to'ldiring
bash deploy/scripts/install-argocd.sh
```

Faqat ArgoCD kerak bo'lsa, `.env`da `ARGOCD_ONLY=true` qiling: Django qiymatlari kerak emas.
Skript oxirida `admin` paroli chiqadi. Authentik SSO `ARGOCD_OIDC_CLIENT_ID` berilganda yoqiladi.

## 4. GHCR image

Birinchi build'dan keyin GitHub → Packages → `student-axror` → Package settings →
**Change visibility → Public** qiling (yoki klasterga `imagePullSecret` qo'shing),
aks holda k8s image'ni tortib ololmaydi.

## Sozlash

- Domen: `deploy/k8s/deployment.yaml` (ConfigMap: `ALLOWED_HOSTS`, `CSRF_TRUSTED_ORIGINS`)
- Authentik URL: ConfigMap'dagi `AUTHENTIK_URL` va `deploy/argocd/values-oidc.yaml`dagi `issuer`
