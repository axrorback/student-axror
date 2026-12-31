# VPS'ga deploy: Authentik + ArgoCD

```
GitHub (main) ──push──▶ Actions: test → image ghcr.io → deploy/k8s newTag commit
                                                              │
VPS (k3s) ◀──sync── ArgoCD (argocd.axror.cloud) ◀───────┘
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

## 2. VPS: DNS va Nginx

DNS (Cloudflare, DNS only): `argocd.axror.cloud` va `student.axror.cloud` → VPS IP.

`/etc/nginx/sites-available/argocd.axror.cloud`:

```nginx
server {
    listen 80;
    server_name argocd.axror.cloud;
    location / {
        proxy_pass http://127.0.0.1:30080;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 300s;
    }
}
```

```bash
sudo ln -s /etc/nginx/sites-available/argocd.axror.cloud /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d argocd.axror.cloud
```

`student.axror.cloud` uchun xuddi shunday, `proxy_pass http://127.0.0.1:30081;`.

## 3. Serverda o'rnatish

80/443-portlar Nginx'da, shuning uchun k3s traefik'siz o'rnatiladi:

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
