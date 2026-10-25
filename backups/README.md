# Respaldos de JV Líderes

`20260621-214157/` es una referencia histórica. Se conserva sin modificaciones.
No es compatible con las reglas y el modelo de asistencia actuales. Su parche
inverso no aplica al árbol actual y su código presenta errores de tipos con el
SDK instalado. No usarlo como procedimiento de recuperación de producción.

Los respaldos nuevos son paquetes ZIP de código y Hosting, con manifiesto
SHA-256 y herramienta de restauración a una carpeta nueva. El código incluye
los cambios locales, aunque todavía no estén confirmados en Git.

Consultar `docs/RESPALDOS.md` para crear, verificar y restaurar un paquete.
Cada paquete conserva su propio `README.md` y, después del ensayo, su informe
`verification.json`. No contiene una exportación de Firestore o Authentication.

Respaldo verificado más reciente: `20260927-020324-UTC/` (también indicado en `LATEST.txt`).
El paquete `20260926-045758-UTC/` es un ensayo intermedio sustituido por este respaldo final.
