"""
Authentik (OIDC) orqali o'qituvchi / admin login.

Authentik'dagi guruhlar Django huquqlariga quyidagicha bog'lanadi:
  AUTHENTIK_STAFF_GROUPS     -> is_staff=True  (teacher_lessons, admin panel)
  AUTHENTIK_SUPERUSER_GROUPS -> is_superuser=True
Hech qaysi guruhga kirmagan foydalanuvchiga login berilmaydi.
"""
from django.conf import settings
from mozilla_django_oidc.auth import OIDCAuthenticationBackend


class AuthentikOIDCBackend(OIDCAuthenticationBackend):

    def _groups(self, claims):
        return set(claims.get("groups") or [])

    def _is_staff(self, claims):
        return bool(self._groups(claims) & set(settings.AUTHENTIK_STAFF_GROUPS))

    def _is_superuser(self, claims):
        return bool(self._groups(claims) & set(settings.AUTHENTIK_SUPERUSER_GROUPS))

    def verify_claims(self, claims):
        if not super().verify_claims(claims):
            return False
        return self._is_staff(claims) or self._is_superuser(claims)

    def filter_users_by_claims(self, claims):
        username = claims.get("preferred_username")
        if username:
            return self.UserModel.objects.filter(username__iexact=username)
        return super().filter_users_by_claims(claims)

    def _sync(self, user, claims):
        user.email = claims.get("email", "") or user.email
        user.first_name = claims.get("given_name", "") or user.first_name
        user.last_name = claims.get("family_name", "") or user.last_name
        is_super = self._is_superuser(claims)
        user.is_superuser = is_super
        user.is_staff = is_super or self._is_staff(claims)
        user.save()
        return user

    def create_user(self, claims):
        username = claims.get("preferred_username") or claims.get("email")
        user = self.UserModel.objects.create_user(username=username, email=claims.get("email", ""))
        user.set_unusable_password()
        return self._sync(user, claims)

    def update_user(self, user, claims):
        return self._sync(user, claims)


def provider_logout(request):
    """Django'dan chiqqanda Authentik sessiyasini ham yopish."""
    from urllib.parse import urlencode
    params = {"post_logout_redirect_uri": request.build_absolute_uri(settings.LOGOUT_REDIRECT_URL)}
    id_token = request.session.get("oidc_id_token")
    if id_token:
        params["id_token_hint"] = id_token
    return f"{settings.OIDC_OP_LOGOUT_ENDPOINT}?{urlencode(params)}"
