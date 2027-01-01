# Versiones de HandPlay

Este documento registra las versiones formales de la aplicación con el
formato **Mayor.Menor.Parche** (`MAJOR.MINOR.PATCH`) y la fecha en que cada
versión quedó declarada en el proyecto.

## Historial

| Versión | Fecha | Build Flutter | Descripción |
| --- | --- | --- | --- |
| `1.0.0` | 2026-09-13 | `+1` | Primera versión declarada en `pubspec.yaml`, presente desde el commit inicial del proyecto. |

Actualmente no hay etiquetas Git de release ni otras versiones formales en el
repositorio. Por eso, los cambios posteriores registrados en `CHANGELOG.md` no
se presentan aquí como versiones publicadas: no tienen una versión ni una fecha
de release verificables.

## Formato de versión

Flutter define la versión en `pubspec.yaml` con esta estructura:

```yaml
version: MAYOR.MENOR.PARCHE+BUILD
```

- **Mayor (`MAJOR`)**: cambio incompatible con versiones anteriores.
- **Menor (`MINOR`)**: funcionalidad nueva compatible.
- **Parche (`PATCH`)**: corrección compatible.
- **Build (`BUILD`)**: número interno de compilación; no forma parte de
  Mayor.Menor.Parche.

La fecha de la tabla es la fecha registrada en Git para el commit donde se
declaró la versión. Para una versión publicada, debe usarse la fecha real de
release y crear una etiqueta Git con el mismo número, por ejemplo `v1.0.0`.
No se debe inferir que cada commit o entrada del changelog sea una nueva
versión.

## Cómo registrar una versión nueva

1. Actualizar `version` en `pubspec.yaml` según el tipo de cambio y aumentar el
   número de build.
2. Añadir una fila a **Historial** con `MAJOR.MINOR.PATCH`, la fecha del
   release, el build y un resumen breve.
3. Crear una etiqueta Git anotada para el release, por ejemplo:

   ```powershell
   git tag -a v1.0.1 -m "Release v1.0.1"
   ```

4. Mantener el detalle de cambios funcionales en `CHANGELOG.md`.
