# Metodología de medición

| Medida | Obtención | Interpretación |
|---|---|---|
| Capacidad y disponible | Foundation, propiedades del volumen seleccionado | Lectura de macOS en el momento del escaneo |
| Utilizado en el volumen | Capacidad menos disponible | Incluye actividad fuera de la carpeta |
| Tamaño lógico | st_size de archivos regulares incluidos | Longitud que vería una aplicación al leer el archivo |
| Bloques atribuidos | st_blocks multiplicado por 512 bytes | Asignación que informa el sistema para esa identidad |
| Recuperación estimada | Bloques atribuidos a bytecode con fuente y evidencia verificadas | Candidatos conservadores para revisión |
| Variación real | Diferencia entre lecturas de disponible | Incluye todas las operaciones concurrentes en el volumen |

Los archivos dispersos pueden tener una longitud lógica muy superior a sus bloques. APFS puede compartir bloques entre clones. Una copia con SHA-256 idéntico también puede compartir bloques físicos. Un snapshot puede retener bloques aunque desaparezca un nombre del árbol. El espacio purgable depende de macOS y de sus políticas. Sumar asignaciones individuales puede superar la ocupación física exclusiva.

El escáner omite enlaces simbólicos, objetos dataless, ubicaciones de proveedores de nube conocidas y montajes de otros dispositivos. Carga una sola vez cada identidad enlazada en el dispositivo. La ruta que recibe los bytes depende del orden de enumeración. Los metadatos propios de directorios, los snapshots y las áreas inaccesibles quedan fuera de la suma de archivos.

La cobertura cuenta carpetas incluida la raíz, archivos regulares únicos, alias duros omitidos, otros elementos omitidos y errores. El índice temporal conserva las rutas de error. La interfaz carga hasta 100 ejemplos y el motor registra hasta 25 ubicaciones representativas por motivo de omisión. Las bibliotecas de Fotos y directorios Library/Photos se omiten antes de descender. En macOS con volúmenes System y Data, escanear la raíz de un volumen puede omitir su volumen compañero. Elige la carpeta de datos o el volumen deseado.

Un escaneo observa un árbol vivo durante un intervalo. El informe comparativo exige la misma ruta, nombre de volumen y configuración de escaneo. La identidad física de un disco de reemplazo con el mismo nombre sigue requiriendo revisión. La beta deja la recuperación atribuible a limpieza como no medida.
