# Seguridad de DiskScope v1.0.0-beta.1

## Superficie y permisos

El recorrido usa metadatos nativos. No sigue enlaces simbólicos ni cruza de dispositivo. Activa la política de hilo que impide materializar objetos dataless. Registra denegaciones y respeta TCC. El panel de Full Disk Access abre los ajustes del sistema, donde el usuario controla el permiso.

La verificación de duplicados abre archivos regulares con O_NOFOLLOW_ANY. Comprueba dispositivo, inodo, tipo, tamaño y fecha antes y después del hash. Las rutas y los argumentos se pasan por separado. Las consultas a Git son locales y se desactivan los hooks, fsmonitor, protocolos de transporte, paginador interactivo y lazy fetch. El inventario manual admite URL de GitHub con propietario y repositorio validados. Copiar el comando no lo ejecuta.

## Escrituras

DiskScope escribe su índice temporal, preferencias, historial local, registros manuales y los informes guardados por el usuario. Si se elige una ubicación existente para un informe interviene el panel nativo de guardado. La cesta y su revalidación son de solo lectura. Esta beta carece de API de retirada, comandos de borrado, elevación de privilegios y telemetría.

## Riesgo residual

Un archivo puede cambiar después de la observación. Una fecha coincidente no demuestra que un árbol completo esté intacto. Un hash igual no prueba bloques físicos exclusivos ni un respaldo. Las extensiones y rutas son heurísticas. La clasificación verde representa evidencia de reconstrucción para bytecode y requiere revisión humana.

El historial contiene rutas locales. Los informes completos y las capturas pueden revelar nombres. La exportación anónima conserva métricas, fecha y tecnologías, que podrían permitir correlación con información externa. Las pruebas se realizaron en un entorno local y no constituyen una auditoría independiente.

Para reportar un problema, comparte un caso sintético reproducible y la versión. Conserva inventarios, credenciales y evidencia privada en tu equipo.
