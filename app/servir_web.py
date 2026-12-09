"""Sirve build/web en http://localhost:8090 para probar la app web.
Las rutas de la app (/login, /socio, ...) devuelven index.html (SPA)."""
import http.server
import os
import sys

CARPETA = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'build', 'web')
PUERTO = int(sys.argv[1]) if len(sys.argv) > 1 else 8090


class Manejador(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=CARPETA, **k)

    def send_head(self):
        ruta = self.translate_path(self.path)
        if not os.path.exists(ruta):
            self.path = '/index.html'
        return super().send_head()


http.server.ThreadingHTTPServer(('127.0.0.1', PUERTO), Manejador).serve_forever()
