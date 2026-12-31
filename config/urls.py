from django.contrib import admin
from django.http import HttpResponse
from django.urls import path , include


def healthz(request):
    return HttpResponse("ok", content_type="text/plain")


urlpatterns = [
    path('admin-panel/', admin.site.urls),
    path('oidc/', include('mozilla_django_oidc.urls')),
    path('healthz/', healthz, name='healthz'),
    path('', include('accounts.urls')),
    path('lessons/', include('lessons.urls')),
    path('attendance/', include('attendance.urls')),
    path('code/', include('codepaste.urls')),
    path('payments/', include('payments.urls')),
]
