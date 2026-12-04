# Verificación de la beta

Pruebas locales del 4 de diciembre de 2026. Apple Silicon, macOS 27.0, Swift 6.4.2. El ejecutable de distribución reportó Mach-O arm64 y versión mínima de macOS 14.0. El arranque en macOS 14 y en un segundo equipo sigue pendiente.

## Pruebas de núcleo

Swift test ejecutó 12 pruebas XCTest sin fallos. Cubren archivos dispersos, conteos de bytes, alias duros, ciclos y raíces simbólicas, límites de profundidad, exclusiones, permisos denegados con usuario sin privilegios, cancelación, marcadores anidados, dependencias dentro de apps, evidencia de bytecode, ramas agrupadas, consultas y filtros.

Los casos de duplicados incluyen alias duros, archivos que desaparecen y dos archivos que comparten principio, final y tamaño pero difieren en el medio. Git se probó con un repositorio temporal, worktree detached, cambio preparado y referencia remota local. También se probaron historial, archivo manual, comparación, anonimización, escape HTML, cuatro exportadores y revalidación después de modificar o retirar una selección de prueba.

Las únicas operaciones de eliminación en estas pruebas se realizaron sobre directorios temporales creados por las propias pruebas. La aplicación carece de una operación de limpieza ejecutable. La prueba de aislamiento verifica que revisar una selección modificada deja intactos los elementos no seleccionados.

## Rendimiento del motor

Compilación release, un lector, árbol sintético con 500 archivos por directorio. Un archivo de cada cien contiene 17 bytes y el resto está vacío. Los datos se crean justo antes de la medición. Se trata de una pasada por tamaño sobre el mismo Mac, con caché del sistema potencialmente caliente. La generación y retirada de los fixtures quedan fuera de la duración del motor.

| Archivos | Segundos del motor | Archivos/s | RSS máx. del proceso | CPU usuario / sistema |
|---:|---:|---:|---:|---:|
| 1 000 | 0.01283 | 77 941 | 10.66 MiB | 0.01 / 0.00 s |
| 10 000 | 0.11919 | 83 900 | 13.89 MiB | 0.12 / 0.00 s |
| 100 000 | 1.19995 | 83 336 | 48.11 MiB | 1.13 / 0.07 s |
| 1 000 000 | 15.98184 | 62 571 | 188.14 MiB | 11.91 / 1.96 s |

RSS y CPU proceden de time -l para el proceso de medición completo, que incluye veinte cálculos del mapa. RSS representa memoria residente máxima del proceso. Los tiempos del motor incluyen los índices finales. El cálculo del mapa de cuatro niveles promedió 0.051, 0.437, 0.679 y 0.030 ms respectivamente. La distribución uniforme del millón de archivos hace que muchas ramas se agrupen enseguida. Estos tiempos miden preparación de segmentos en SQLite y CPU, no fotogramas por segundo. El benchmark de metadatos no incluye hashing masivo.

## Interfaz y distribución

- Se verificó la imagen de disco, se montó en lectura, se copió la app a Aplicaciones del usuario, se comparó el bundle con la copia montada y se verificó la firma. El ejecutable abrió tras desmontar la imagen.
- Se verificaron selección y doble clic en Canvas, cambio de migas y lista, búsqueda global, cambio de sección por teclado, consulta de duplicados y exportación por el panel nativo de guardado.
- Con un fixture de 240 000 archivos, Accesibilidad de macOS observó la transición de pausa en 25.1 ms, de reanudación en 35.1 ms y de cancelación hasta volver a habilitar la selección en 29.6 ms. Una medición por acción. Estas latencias incluyen sondeo externo de controles.
- Se renderizaron los PDF y se inspeccionaron sus páginas. Se comprobó la consistencia de filas JSON, CSV y HTML para los cuatro tipos. Las capturas muestran únicamente la ventana de DiskScope, con rutas relativas y archivos distribuidos con herramientas de desarrollo.
- Se comprobó el explorador instalado en español con modo oscuro y en inglés con modo claro. El modo automático sigue la apariencia del sistema. Falta probar cambios de apariencia del sistema en vivo y la ejecución en macOS 14.
- El instalador local incluye una app con firma ad hoc. No se ejecutó notarización ni se desactivaron las protecciones del sistema.
