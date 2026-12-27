# Rutas Monterrey

Aplicación móvil en **Flutter** para consultar rutas de transporte público, recorridos y paradas en el área metropolitana de Monterrey, diseñada con un enfoque **offline-first** para seguir funcionando sin conexión a internet.

## Características principales

* **Mapa interactivo (`flutter_map`):** visualización de recorridos mediante polilíneas, marcadores de paradas con detalle y ubicación del usuario.
* **Búsqueda y consulta de rutas:** filtrado por nombre o destino desde la interfaz principal.
* **Respaldo sin conexión (`SharedPreferences`):** almacenamiento local de las respuestas JSON de rutas y paradas junto con una marca de tiempo en formato **ISO8601** para controlar la frescura de los datos.
* **Manejo de latencia (`http`):** límite de espera (*timeout*) de **10 segundos** en las peticiones de red para evitar bloqueos por arranques en frío (*cold starts*) en el servidor.
* **Retroalimentación visual (UI):**
  * Banner de estado cuando la app muestra datos en caché, indicando la fecha de la última sincronización.
  * Aviso discreto sobre el mapa (`errorTileCallback` en `TileLayer`) cuando no es posible descargar mosaicos (*tiles*) de OpenStreetMap por falta de conexión.

## Stack tecnológico

* **Flutter / Dart**
* **`flutter_map`** (renderizado de mapa, *tiles*, polilíneas y marcadores)
* **`http`** (consumo de API con *timeout* de 10 s)
* **`shared_preferences`** (persistencia local de caché y *timestamps*)

## Flujo de ejecución y pruebas

Desde la raíz del proyecto en PowerShell:

```powershell
# Análisis estático
flutter analyze lib\main.dart

# Compilar APK de liberación
flutter build apk --release

# Instalar en dispositivo físico vía ADB
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
& $adb install -r .\build\app\outputs\flutter-apk\app-release.apk```


