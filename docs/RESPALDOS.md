# Respaldo y restauración de la aplicación

## Crear un respaldo

Desde la raíz del proyecto, con Python 3.10+, Git, Flutter y Node.js instalados:

```powershell
flutter analyze lib test
flutter test
npm --prefix functions test
npm --prefix functions run check
flutter build web --no-pub
python scripts/backup.py create
```

El resultado se guarda en `backups/FECHA-HORA-UTC/`. Contiene:

- `source.zip`: código, assets, plataformas, pruebas, funciones, reglas, índices,
  configuración y archivos de bloqueo de dependencias del árbol de trabajo.
  Incluye archivos nuevos aún no confirmados en Git y cambios locales.
- `hosting.zip`: contenido de `build/web` tal como estaba al crear el paquete.
- `manifest.json`: inventarios, SHA-256, commit de referencia y estado de Git.
- `backup_tool.py`: herramienta autónoma, sin dependencias de terceros.

Se excluyen los respaldos anteriores, cachés, SDK, paquetes instalados, secretos
de entorno, claves de firma y el historial Git. Los archivos fuente ignorados
por Git tampoco se incorporan: revisar el manifiesto si se agregan excepciones.

El código Flutter fuente es portable; solo se entrega el binario web. Para
Android/iOS se necesitan sus herramientas y credenciales de firma externas.

## Restaurar sin tocar el proyecto existente

Desde la carpeta del paquete:

```powershell
python backup_tool.py verify --backup .
python backup_tool.py restore --backup . --destination C:/recuperacion/jv-restaurado
```

El destino **no debe existir**. Se comprueba cada archivo antes y después de
extraer. Una discrepancia detiene el proceso. No se sobrescriben carpetas, no
se aplica el parche histórico y no se publica nada automáticamente.

En el proyecto restaurado:

```powershell
flutter pub get --enforce-lockfile
npm --prefix functions ci
flutter analyze lib test
flutter test
npm --prefix functions test
npm --prefix functions run check
flutter build web --no-pub
```

Si las dependencias están en la caché local, se puede agregar `--offline` a
`flutter pub get` y `npm ci`. Conserva los lockfiles: no usar `pub upgrade` ni
`npm update` como parte de la recuperación. Usa las versiones del SDK indicadas
en el informe de verificación de ese paquete.

Para la revisión funcional, iniciar los emuladores como explica `README.md`.
Las pruebas unitarias no sustituyen la revisión de permisos con emuladores ni
una sesión autenticada de administrador y líder.

## Alcance de una recuperación de producción

Este paquete **no contiene los datos de Firestore ni las cuentas de
Authentication**. Tampoco guarda IAM, configuración de App Check, secretos del
servidor ni claves de firma. El respaldo de datos de septiembre mencionado en
`DESPLIEGUE_2026-09-12.md` es histórico; no es una copia actual de los datos.

Antes de una recuperación de producción, verificar que datos, funciones,
reglas y frontend son compatibles. Recuperar solo Hosting no revierte datos ni
funciones. No volver a ejecutar la migración como un paso automático del restore.
Los archivos de configuración apuntan a `grupo-juvenil-morados`, base `mora2`.
El ensayo de restauración no requiere conectarse ni modificar producción.

Guardar una segunda copia del paquete en almacenamiento independiente. Los
hashes detectan corrupción accidental; el manifiesto no tiene firma digital.

## Respaldo histórico

`backups/20260621-214157/` se conserva intacto como referencia. No debe mezclarse
con los archivos actuales: contiene código, reglas y dependencias anteriores.
Las carpetas de backups y ensayos se excluyen del análisis de Dart para que no
se confundan con el código activo.
