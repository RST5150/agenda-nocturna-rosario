# Agenda nocturna de Rosario

Calendario de los eventos de la [agenda municipal de Rosario](https://www.rosario.gob.ar/inicio/agenda), pensado para encontrar propuestas de noche. Filtra por horario nocturno (desde las 19:00) y por tipo de lugar (espacio público, dudoso o cerrado).

## Cómo funciona

1. `scripts/scrape.ps1` recorre la agenda y las fichas de cada evento y guarda `data/raw.json`.
2. `scripts/export.ps1` (con `scripts/classify.ps1`) calcula las fechas de cada evento, marca si es nocturno y si el lugar parece un espacio público, y escribe `site/eventos.json` y `site/meta.json`.
3. `site/index.html` es el calendario; lee esos dos archivos.
4. El workflow `.github/workflows/actualizar.yml` repite todo cada día a las 06:00 (hora de Argentina) y publica `site/` en GitHub Pages. También se puede lanzar a mano desde la pestaña Actions.

Si la extracción trae menos de 20 eventos, el workflow falla y se mantiene la última versión publicada.

## Clasificación de lugares

La agenda oficial no indica si un evento es al aire libre. La clasificación sale de palabras clave del nombre del lugar (plaza, calle, monumento, costanera, parque...). Es una estimación: "Dudoso" marca los casos con datos mixtos o insuficientes. Las palabras clave están en `scripts/classify.ps1`.

## Probar en local (Windows, PowerShell 5.1)

```powershell
./scripts/scrape.ps1
./scripts/export.ps1
```

Para ver la página hace falta servir la carpeta `site` por HTTP (el navegador no permite `fetch` desde `file://`).

Los datos pertenecen a la Municipalidad de Rosario.