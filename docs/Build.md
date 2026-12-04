# Compilación y distribución local

Requisitos de la beta distribuida: Mac con Apple Silicon y macOS 14 o posterior. Para compilar, instala Xcode con soporte de Swift Package Manager. El manifiesto declara Swift tools 5.10. El entorno verificado utilizó el compilador Apple Swift 6.4.2.

~~~sh
swift test
swift run DiskScope
bash scripts/package.sh
(cd dist && shasum -a 256 -c SHA256SUMS.txt)
hdiutil verify dist/DiskScope-1.0.0-beta.1-arm64.dmg
~~~

El script genera el ejecutable arm64, el icono propio y el bundle, aplica firma ad hoc y crea un DMG comprimido con enlace a Applications. La app también puede copiarse a la carpeta Aplicaciones del usuario. El hash corresponde al DMG generado en esa ejecución.

Para el benchmark se usa un ejecutable de producción y archivos temporales propios. El cuarto tamaño crea un millón de archivos reales y puede tardar más en generarlos o retirarlos que en escanearlos.

~~~sh
swift build -c release --product diskbench
python3 scripts/benchmark.py "$(swift build -c release --show-bin-path)/diskbench" 1000 10000 100000 1000000
~~~

Para exportar las cuatro familias de informes en los cuatro formatos, ejecuta diskbench con una carpeta de lectura y un directorio de salida nuevo fuera de la carpeta analizada. Se realizan dos escaneos para el comparativo.

~~~sh
swift run -c release diskbench Sources --export ./sample-reports
~~~

La firma ad hoc cubre la integridad del bundle local. Developer ID, notarización y el comportamiento de Gatekeeper después de una descarga desde Internet requieren verificación aparte. La prueba local conserva las protecciones de macOS.
