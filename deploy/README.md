# Uy serverga deploy: Authentik + ArgoCD

```
GitHub (main) ──push──▶ Actions: test → image ghcr.io → deploy/k8s newTag commit
                                                              │
uy server (k8s) ◀──sync── ArgoCD (argocd.axror.cloud) ◀───────┘
```

## 1. Authentik'da ikkita provider yarating

**Applications → Create with Provider → OAuth2/OpenID Connect**

| | student-axror | ArgoCD |
|---|---|---|
| Application slug | `student-axror` | `argocd` |
| Client type | Confidential | Confidential |
| Redirect URI | `https://student.axror.cloud/oidc/callback/` | `https://argocd.axror.cloud/auth/callback` |
| Signing key | authentik Self-signed Certificate (RS256) | xuddi shunday |

Guruhlar (Directory → Groups):

- `student-axror-teachers`: Django'da `is_staff` (teacher_lessons, admin panel)
- `student-axror-admins`: Django'da `is_superuser`
- `argocd-admins`: ArgoCD'da `role:admin`, qolganlar faqat o'qiy oladi

Ikkala guruhning hech biriga kirmagan foydalanuvchi ilovaga Authentik orqali kira olmaydi.
Talabalar avvalgidek Acharya login bilan kiradi.

## 2. DNS

`argocd.axror.cloud` va `student.axror.cloud` uy serveringizning ingress manziliga
(public IP yoki Cloudflare Tunnel) yo'naltirilishi kerak.

## 3. Serverda o'rnatish

```bash
git clone https://github.com/axrorback/student-axror.git && cd student-axror
cp deploy/scripts/.env.example deploy/scripts/.env   # to'ldiring
bash deploy/scripts/install-argocd.sh
```

Skript ArgoCD'ni o'rnatadi, `student-axror-env` Secret'ni yaratadi va
`deploy/argocd/application.yaml`ni qo'llaydi. Oxirida admin parolini chiqaradi.

## 4. GHCR image

Birinchi build'dan keyin GitHub → Packages → `student-axror` → Package settings →
**Change visibility → Public** qiling (yoki klasterga `imagePullSecret` qo'shing),
aks holda k8s image'ni tortib ololmaydi.

## Sozlash

- Domen: `deploy/k8s/ingress.yaml` va `deploy/k8s/deployment.yaml` (ConfigMap: `ALLOWED_HOSTS`, `CSRF_TRUSTED_ORIGINS`)
- Authentik URL: ConfigMap'dagi `AUTHENTIK_URL` va `deploy/argocd/values.yaml`dagi `issuer`
- Ingress klassi: default IngressClass ishlatiladi (k3s'da traefik). nginx bo'lsa `ingressClassName: nginx` qo'shing.
- Cloudflare Tunnel ishlatsangiz, ingress'lardagi `cert-manager.io/cluster-issuer` annotatsiyasi va `tls` kerak emas.
