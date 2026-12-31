from django.contrib.auth.models import User
from django.test import TestCase, override_settings

from accounts.oidc import AuthentikOIDCBackend


@override_settings(
    AUTHENTIK_STAFF_GROUPS=["teachers"],
    AUTHENTIK_SUPERUSER_GROUPS=["admins"],
)
class AuthentikBackendTests(TestCase):
    def setUp(self):
        self.backend = AuthentikOIDCBackend.__new__(AuthentikOIDCBackend)
        self.backend.UserModel = User

    def claims(self, groups):
        return {"email": "t@axror.cloud", "preferred_username": "teacher1", "groups": groups}

    def test_rejects_user_without_group(self):
        self.assertFalse(self.backend.verify_claims(self.claims(["students"])))

    def test_teacher_becomes_staff(self):
        c = self.claims(["teachers"])
        self.assertTrue(self.backend.verify_claims(c))
        user = self.backend.create_user(c)
        self.assertTrue(user.is_staff)
        self.assertFalse(user.is_superuser)
        self.assertFalse(user.has_usable_password())

    def test_admin_becomes_superuser_and_demotion_syncs(self):
        user = self.backend.create_user(self.claims(["admins"]))
        self.assertTrue(user.is_superuser and user.is_staff)
        user = self.backend.update_user(user, self.claims(["teachers"]))
        self.assertFalse(user.is_superuser)
        self.assertTrue(user.is_staff)

    def test_matches_existing_user_by_username(self):
        User.objects.create_user("Teacher1")
        self.assertEqual(self.backend.filter_users_by_claims(self.claims([])).count(), 1)


@override_settings(STORAGES={
    "default": {"BACKEND": "django.core.files.storage.FileSystemStorage"},
    "staticfiles": {"BACKEND": "django.contrib.staticfiles.storage.StaticFilesStorage"},
})
class PagesTests(TestCase):
    def test_healthz(self):
        self.assertEqual(self.client.get("/healthz/").content, b"ok")

    def test_admin_login_renders(self):
        self.assertEqual(self.client.get("/admin-panel/login/", secure=True).status_code, 200)

    @override_settings(AUTHENTIK_ENABLED=True)
    def test_login_pages_show_authentik_button(self):
        r = self.client.get("/admin-panel/login/", secure=True)
        self.assertContains(r, "/oidc/authenticate/")
        r = self.client.get("/", secure=True)
        self.assertContains(r, "/oidc/authenticate/")
