# Respaldo de aplicación 20260926-045758-UTC

Incluye código del árbol de trabajo y Hosting compilado. El commit del manifiesto es una referencia: también se incluyeron los cambios locales y archivos nuevos.

Desde esta carpeta, con Python 3.10 o superior:

```powershell
python backup_tool.py verify --backup .
python backup_tool.py restore --backup . --destination C:/ruta/nueva/jv-restaurado
```

El destino debe ser nuevo. La herramienta verifica los hashes antes de extraer y después de restaurar. No elimina, sobrescribe ni despliega nada. Hosting se restaura en build/web. Consulta docs/RESPALDOS.md dentro del proyecto restaurado para instalar dependencias y validar.

No incluye Firestore, Authentication, secretos, variables de entorno reales, IAM, claves de firma, node_modules, SDK ni historial Git. Las configuraciones públicas de Firebase sí están incluidas. Los hashes detectan corrupción, pero no sustituyen una firma de autenticidad.
