# Arquitectura

DiskScope es un paquete Swift para macOS 14. Esta base permite NavigationSplitView, Charts, gestos espaciales, Canvas y los modificadores de interfaz utilizados. La compilación declara el deployment target 14.0. Las pruebas de ejecución se realizaron en macOS 27 sobre arm64.

## Flujo

1. SwiftUI entrega la URL elegida a Model. El modelo conserva el último inventario terminado mientras procesa uno nuevo.
2. Scanner recorre el volumen en una tarea de utilidad. Un adaptador C abre fts con recorrido físico, sin cambiar el directorio de trabajo y limitado al dispositivo inicial. El hilo desactiva la materialización de archivos dataless y restaura la política al terminar.
3. Una pila acumula descendientes por directorio. Un conjunto almacena identidades de inodos con múltiples enlaces. Las filas se insertan con sentencias preparadas en una base SQLite temporal. Cada archivo aporta bytes una sola vez.
4. Al completar el recorrido se construyen índices para tamaño, categoría y relación padre/hijo. Las consultas de ramas y resultados están acotadas. Las notificaciones de progreso se espacian al menos 120 ms.
5. Canvas recibe segmentos normalizados construidos a partir del índice. La geometría es independiente de SwiftUI. El mapa reagrupa segmentos pequeños y la tabla ofrece páginas de 100 hijos.
6. Ledger conserva resúmenes y registros de archivo en Application Support. El índice detallado se libera al reemplazarlo o cerrar la app. La base persistente conserva hasta 500 tamaños de proyecto por resumen para comparar alcances equivalentes.
7. Report construye filas y etiquetas a partir del índice. Cada exportador opera sobre el mismo modelo. La anonimización ocurre antes de renderizar o serializar.

## Distribución del código

- DiskCore contiene el recorrido, SQLite, clasificación, consultas, hashing, historial e informes.
- NativeFS expone adaptadores a fts, SQLite y políticas del sistema.
- DiskScope contiene el estado de interfaz, la barra lateral, exploración e interacción nativas.
- DiskBench mide el motor de producción y puede generar informes anonimizados en un directorio nuevo.
- Los scripts de empaquetado dibujan el icono, construyen el bundle y verifican la imagen de disco.

La cancelación se comprueba durante el recorrido, en la construcción de índices y entre bloques de hashing. Una llamada al sistema bloqueada por permisos o por un dispositivo lento depende del tiempo de respuesta de macOS. La pausa se aplica entre pasos del recorrido.
