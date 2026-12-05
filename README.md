# DiskScope

**Understand your storage. Reclaim your space.**

Analizador nativo de almacenamiento para Apple Silicon. Selecciona una carpeta o volumen, explora sus anillos y consulta por qué un archivo o dependencia ocupa espacio.

![Explorador radial de una carpeta de herramientas de desarrollo](docs/images/explorer.png)

**Day 04 / 30 · poshoDEV · v1.0.0-beta.1 · macOS 14+ · MIT**

## Qué puedes hacer

- Escanear metadatos con pausa, cancelación, exclusiones y límites de profundidad.
- Explorar la jerarquía con un mapa radial, tabla paginada, inspector y Finder.
- Buscar en el inventario y ordenar por tamaño, fecha o nombre.
- Inspeccionar proyectos, dependencias, compilaciones, modelos y registros de worktrees.
- Verificar duplicados mediante SHA-256 y reunir una selección de revisión.
- Registrar instrucciones de recuperación para proyectos archivados.
- Comparar resúmenes locales y exportar PDF, HTML, CSV o JSON con anonimización opcional.

La beta trabaja en modo de solo lectura sobre el árbol analizado. Smart Cleanup produce un plan de revisión. Las mediciones del volumen y el inventario pueden abarcar conjuntos distintos de datos.

## Compilación rápida

Con Xcode y su toolchain de Swift en macOS:

~~~sh
swift test
bash scripts/package.sh
open dist/DiskScope.app
~~~

Descarga el DMG para Apple Silicon y comprueba su SHA-256 con el manifiesto adjunto. [Prerelease v1.0.0-beta.1](https://github.com/Perrodevs/diskscope/releases/tag/v1.0.0-beta.1)

## Límites de la beta

Smart Cleanup permite revisar y exportar una selección. La retirada de archivos y de worktrees sigue pendiente. El buscador de duplicados alcanzó **716 MiB de memoria residente** en una validación real. Permisos de macOS, exclusiones y límites de volumen condicionan la cobertura. En APFS, los clones y snapshots pueden compartir o retener bloques, por lo que el tamaño lógico y los bloques atribuidos no predicen con exactitud cuánto espacio físico se liberaría.

La aplicación utiliza firma ad hoc. La firma Developer ID y la notarización de Apple están pendientes.

## Documentación

[Manual de usuario](docs/Manual.md) · [Arquitectura](docs/Architecture.md) · [Medición APFS](docs/Measurement.md) · [Clasificación y limitaciones](docs/Policy.md) · [Investigación](docs/Research.md) · [Compilación](docs/Build.md) · [Pruebas y rendimiento](docs/Testing.md) · [Seguridad](SECURITY.md)

The application includes English and Spanish interfaces. Choose a scope from the Scan menu, click a ring to inspect it, and double-click a folder to drill down. Reports can be saved locally with file paths and volume names anonymized.
