# Clasificación y alcance de la beta

| Nivel | Evidencia y consecuencia |
|---|---|
| Verde | Bytecode con nombre de caché CPython, directorio de proyecto marcado, módulo fuente presente y cabecera timestamp cuyo tamaño y fecha coinciden con la fuente. Es un candidato a regeneración. |
| Amarillo | Artefacto de compilación o dependencia con manifiesto hermano, o ubicación reconocida de caché. Puede contener trabajo local o ser necesario para una herramienta activa. |
| Rojo | Datos personales reconocibles, código, modelos, aplicaciones, SDK, llaveros, sesiones y otras ubicaciones sensibles. Se tratan como protegidos. |
| Gris | Evidencia insuficiente para justificar una retirada. Revisar el propietario y el contenido. |

Una carpeta llamada build o node_modules puede aparecer en su categoría sin entrar a la lista de candidatos. Los paquetes de aplicaciones y directorios protegidos transmiten su protección a los hijos. Las raíces anidadas se pueden explorar individualmente. El desglose de propiedad de un proyecto excluye las raíces hijas. Los totales inclusivos de dos proyectos anidados no deben sumarse.

La cesta siempre parte vacía tras un nuevo escaneo. El usuario puede añadir elementos para documentarlos. Revalidar compara dispositivo, inodo, tipo, fecha con nanosegundos y, para archivos, tamaño. Para directorios esta prueba cubre su propia entrada y no prueba que cada descendiente permanezca intacto.

## Límites conocidos

- La ejecución de limpieza, el vaciado de la Papelera y la retirada de worktrees están reservados. Regeneración, respaldo y actividad de procesos requieren pruebas específicas para operar.
- Los worktrees exponen ruta, repositorio principal, rama, HEAD, bloqueo, coincidencias exactas de refs remotas locales y cambios preparados en el repositorio seleccionado. Faltan cambios sin preparar, archivos sin seguimiento, última actividad verificada y procesos activos. Una referencia local no comprueba un respaldo remoto. Los worktrees de Codex se protegen incluso cuando se reconoce su marcador Git.
- La identificación de tecnología usa marcadores. React/Next, Tauri y 3DS dependen de evidencias específicas. Modelos y cuantización se identifican por extensión, nombre o ruta. El análisis de manifiestos internos de Ollama, índices de repositorios de modelos y deduplicación específica de modelos es parcial.
- La comprobación SHA-256 se inicia a petición. Omite archivos vacíos, protegidos y no disponibles. El informe de redundancia expresa bytes lógicos. Los resultados de duplicados pueden consumir memoria adicional cuando hay conjuntos masivos de coincidencias exactas.
- Las listas de proyectos, candidatos, modelos, cachés y repositorios entregan hasta 500 resultados por vista. El explorador paginado conserva todas las entradas incluidas. El mapa limita ramas y profundidad. El treemap, la observación incremental con FSEvents y un selector de concurrencia quedan pendientes.
- El inventario de archivo admite alta y edición manual. La visita al enlace de GitHub requiere Internet. Git remoto, subidas y restauraciones automáticas quedan fuera de la beta.
- La interfaz ofrece inglés y español. Los nombres de tecnologías, los informes y algunos diagnósticos técnicos utilizan inglés. Arranca sin iniciar un escaneo salvo selección explícita o argumento de vista previa.
- El historial conserva resúmenes. Los cambios de espacio libre entre dos fechas pueden deberse a otras aplicaciones. El historial de recuperación por limpieza requiere operaciones ejecutadas.
