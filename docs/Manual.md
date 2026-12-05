# Manual de usuario

1. Abre DiskScope y usa **Escanear → Elegir carpeta** (⌘O). También puedes seleccionar tu carpeta personal o un volumen montado. El escaneo se inicia únicamente en el alcance elegido.
2. Consulta **Resumen** (⌘1). El primer panel muestra el volumen completo. La distribución de colores y los contadores corresponden a la selección escaneada. Revisa la cobertura cuando falten ubicaciones.
3. Abre **Explorador** (⌘2). Pasa el puntero sobre un anillo, haz clic para inspeccionar y doble clic sobre una carpeta para entrar. Las migas superiores permiten regresar a cualquier antecesor. Ajusta los anillos visibles. El selector Color permite distinguir ramas o usar los mismos colores de categoría que el resumen. El inspector abre las carpetas directamente en Finder. Los segmentos grises agrupan elementos pequeños cuya lista se puede recorrer por páginas.
4. Abre **Archivos grandes** para ordenar, buscar o filtrar por extensión, tamaño, categoría o antigüedad. ⌘F busca en rutas de todo el inventario. Mostrar en Finder revela el elemento seleccionado.
5. Consulta las herramientas de desarrollo. En **Proyectos** selecciona una raíz para ver su desglose. **Worktrees** lee registros Git locales. **Duplicados** requiere iniciar la verificación de contenido.
6. Usa **Añadir a revisión** y abre **Revisión de limpieza**. Puedes revalidar metadatos y exportar el plan. Las operaciones de limpieza están deshabilitadas en esta versión. Mover manualmente algo a la Papelera puede conservar su espacio hasta vaciarla.
7. En **Informes**, selecciona tipo y formato. La exportación anonimizada reemplaza rutas, nombres del volumen y nombres de archivo por etiquetas. Revisa el resultado antes de compartirlo. La comparación necesita dos escaneos equivalentes con historial.
8. En **Archivo de proyectos** registra un repositorio, commit, rama e instrucciones de compilación. El estado de verificación lo declara el usuario. El comando de clonación se copia como texto.
9. En **Ajustes** configura idioma, apariencia, unidades, retención, profundidad y exclusiones. Cada línea de exclusión es un nombre exacto o una ruta absoluta. El modo de rutas relativas afecta al explorador y al resumen. Para capturas, selecciona una carpeta cuyos propios nombres sean aptos para compartir.

**Permisos.** macOS evalúa el acceso a cada ubicación. Puedes elegir un directorio más pequeño mediante el panel nativo. Si macOS deniega acceso, el escáner registra la omisión. La app ofrece un enlace a Ajustes del Sistema para consultar Full Disk Access.

**Privacidad del historial.** Los resúmenes incluyen el alcance local y las rutas de proyectos incluidas en la comparación. Desactiva el historial para escaneos posteriores o usa Borrar historial para borrar resúmenes anteriores. El archivo manual de recuperación se conserva por separado.
