# Respaldo de aplicación 20260927-020324-UTC

Incluye código del árbol de trabajo y Hosting compilado. El commit del manifiesto es una referencia: también se incluyeron los cambios locales y archivos nuevos.

Desde esta carpeta, con Python 3.10 o superior:

```powershell
python backup_tool.py verify --backup .
python backup_tool.py restore --backup . --destination C:/ruta/nueva/jv-restaurado
```

El destino debe ser nuevo. La herramienta verifica los hashes antes de extraer y después de restaurar. No elimina, sobrescribe ni despliega nada. Hosting se restaura en build/web. Consulta docs/RESPALDOS.md dentro del proyecto restaurado para instalar dependencias y validar.

No incluye Firestore, Authentication, secretos, variables de entorno reales, IAM, claves de firma, node_modules, SDK ni historial Git. Las configuraciones públicas de Firebase sí están incluidas. Los hashes detectan corrupción, pero no sustituyen una firma de autenticidad.

## Verificación realizada

Restauración íntegra a carpeta nueva, análisis sin incidencias y 28 pruebas Flutter aprobadas. Backend: 3 pruebas y validación de sintaxis aprobadas sobre archivos restaurados idénticos por SHA-256. El binario web se compiló antes de empaquetar. Ver `verification.json` para alcance y herramientas.
