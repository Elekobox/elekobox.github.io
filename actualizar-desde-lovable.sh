#!/usr/bin/env bash
# Trae los últimos cambios de Lovable (repo privado Elekobox/elekobox-digital-showcase),
# genera la web estática y la publica en https://elekobox.github.io/
# Uso (Git Bash):  bash actualizar-desde-lovable.sh
set -euo pipefail
WEB="$(cd "$(dirname "$0")" && pwd)"
SRC="/d/Claude/elekobox-lovable"
PUBLICADA="https://elekobox-digital-showcase.lovable.app"

[ -d "$SRC/.git" ] || gh repo clone Elekobox/elekobox-digital-showcase "$SRC"
cd "$SRC"
# Esta copia solo sirve para compilar: se descartan los archivos que cambia el build
git checkout -q -- .
grep -qx "package-lock.json" .git/info/exclude || echo "package-lock.json" >> .git/info/exclude
grep -qx "vite.pages.config.ts" .git/info/exclude || echo "vite.pages.config.ts" >> .git/info/exclude
git pull --ff-only -q
npm install --no-audit --no-fund --silent

# Config de build estático (no se sube a Lovable)
cat > vite.pages.config.ts <<'EOF'
import { defineConfig } from "@lovable.dev/vite-tanstack-config";
export default defineConfig({
  tanstackStart: { server: { entry: "server" }, prerender: { enabled: true, crawlLinks: false }, pages: [{ path: "/" }] },
  nitro: false,
});
EOF
rm -rf dist
npx vite build --config vite.pages.config.ts >/dev/null
[ -f dist/client/index.html ] || { echo "ERROR: no se generó index.html"; exit 1; }

# Copiar a la carpeta publicada (se borra lo generado antes, se conservan .git, logo y scripts)
cd "$WEB"
find . -mindepth 1 -maxdepth 1 ! -name .git ! -name .gitignore ! -name .nojekyll ! -name logo.png \
  ! -name actualizar-desde-lovable.sh ! -name encargo-lovable.md \
  ! -name 'google*.html' ! -name sitemap.xml -exec rm -rf {} +
cp -r "$SRC/dist/client/." .
touch .nojekyll
grep -q "^Sitemap:" robots.txt || printf "\nSitemap: https://elekobox.github.io/sitemap.xml\n" >> robots.txt

# Imágenes que Lovable guarda en su servidor (/__l5e/assets-v1/...): se descargan de la web publicada en Lovable
for f in "$SRC"/src/assets/*.asset.json; do
  [ -e "$f" ] || continue
  url=$(python -I -c "import json,sys;print(json.load(open(sys.argv[1]))['url'])" "$f")
  mkdir -p ".${url%/*}"
  curl -fsSL "$PUBLICADA$url" -o ".$url" || { echo "ERROR: no se pudo descargar $url"; exit 1; }
done

if grep -q "lovable-badge\|__l5e/events" index.html; then echo "AVISO: el HTML trae cosas de Lovable"; fi
git add -A
if git diff --cached --quiet; then echo "Sin cambios."; exit 0; fi
git commit -qm "Web actualizada desde Lovable"
git push -q
echo "Publicado en https://elekobox.github.io/ (tarda 1-2 minutos en verse)."
