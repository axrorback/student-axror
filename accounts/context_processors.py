from django.conf import settings


def authentik(request):
    return {"AUTHENTIK_ENABLED": settings.AUTHENTIK_ENABLED}
