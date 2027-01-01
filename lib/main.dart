import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:latlong2/latlong.dart';
import 'dart:math';

void main() {
  runApp(const RutasMonterreyApp());
}

class RutasMonterreyApp extends StatelessWidget {
  const RutasMonterreyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rutas Monterrey',
      theme: ThemeData(colorSchemeSeed: Colors.blue, useMaterial3: true),
      home: const MapaRutasScreen(),
    );
  }
}

class MapaRutasScreen extends StatefulWidget {
  const MapaRutasScreen({super.key});

  @override
  State<MapaRutasScreen> createState() => _MapaRutasScreenState();
}

class _MapaRutasScreenState extends State<MapaRutasScreen> {
  static const String apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'https://rutas-monterrey-api.onrender.com',);
  static const LatLng monterreyCenter = LatLng(25.6866, -100.3161);

  List<dynamic> rutas = [];
  bool cargando = false;
  String? errorMsg;
  int? rutaSeleccionadaId;
  List<LatLng> puntosRutaSeleccionada = [];
  List<dynamic> paradasRutaSeleccionada = [];
  bool cargandoRuta = false;
  final MapController _mapController = MapController();
  final TextEditingController _busquedaController = TextEditingController();
  String _textoBusqueda = '';
  bool _usandoCacheRutas = false;
  String? _ultimaSyncRutas;
  bool _usandoCacheParadas = false;
  String? _ultimaSyncParadas;
  bool _avisoTilesSinRed = false;
  bool _errorSinCache = false;
  String _mensajeEstado = '';

  @override
  void initState() {
    super.initState();
    cargarRutas();
    _cargarFavoritas();
    _obtenerUbicacionUsuario(centrarMapa: false);
  }

  @override
  void dispose() {
    _busquedaController.dispose();
    super.dispose();
  }

  LatLng? _ubicacionUsuario;
  bool _cargandoUbicacion = false;

  Future<void> cargarDetalleRuta(int rutaId) async {
    setState(() {
      rutaSeleccionadaId = rutaId;
      cargandoRuta = true;
      _errorSinCache = false;
      _mensajeEstado = '';

    });
    try {
      final res = await http.get(Uri.parse('$apiBaseUrl/rutas/$rutaId/parada'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        await _guardarDetalleRutaCache(rutaId.toString(), res.body);
        final detalle = jsonDecode(res.body) as Map<String, dynamic>;
        final paradasJson = (detalle['paradas'] as List<dynamic>?) ?? [];
        final paradasValidas = paradasJson
            .whereType()
            .map((e) => Map<String, dynamic>.from(e))
            .where((item) => item['latitud'] != null && item['longitud'] != null)
            .toList()
          ..sort((a, b) => ((a['id'] as num?)?.toInt() ?? 0).compareTo((b['id'] as num?)?.toInt() ?? 0));
        final puntos = paradasValidas
            .map((p) => LatLng((p['latitud'] as num).toDouble(), (p['longitud'] as num).toDouble()))
            .toList();
        if (!mounted) return;
        setState(() {
          paradasRutaSeleccionada = paradasValidas;
          puntosRutaSeleccionada = puntos;
          cargandoRuta = false;
          _usandoCacheParadas = false;
          _ultimaSyncParadas = DateTime.now().toIso8601String();
        });
        if (puntos.isNotEmpty) _mapController.move(puntos.first, 14.0);
      } else {
        final cached = await _leerDetalleRutaCache(rutaId.toString());
        if (cached.json != null && mounted) {
          final detalle = jsonDecode(cached.json!) as Map<String, dynamic>;
          final paradasJson = (detalle['paradas'] as List<dynamic>?) ?? [];
          final paradasValidas = paradasJson
              .whereType()
              .where((item) => item['latitud'] != null && item['longitud'] != null)
              .toList()
            ..sort((a, b) => ((a['id'] as num?)?.toInt() ?? 0).compareTo((b['id'] as num?)?.toInt() ?? 0));
          final puntos = paradasValidas
              .map((p) => LatLng((p['latitud'] as num).toDouble(), (p['longitud'] as num).toDouble()))
              .toList();
          setState(() {
            paradasRutaSeleccionada = paradasValidas;
            puntosRutaSeleccionada = puntos;
            cargandoRuta = false;
            _usandoCacheParadas = true;
            _ultimaSyncParadas = cached.ts;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Mostrando paradas guardadas')),
          );
          return;
        }
        if (!mounted) return;
        setState(() {
           cargandoRuta = false;
           _errorSinCache = true;
           _mensajeEstado = 'No se pudo cargar la ruta ni hay respaldo guardado.';
         });
      }
    } catch (_) {
      final cached = await _leerDetalleRutaCache(rutaId.toString());
      final jsonCache = cached.json;
      if (jsonCache != null && mounted) {
        final detalle = jsonDecode(jsonCache) as Map<String, dynamic>;
        final paradasJson = (detalle['paradas'] as List<dynamic>?) ?? [];
        final paradasValidas = paradasJson
            .whereType()
            .where((item) => item['latitud'] != null && item['longitud'] != null)
            .toList()
          ..sort((a, b) => ((a['id'] as num?)?.toInt() ?? 0).compareTo((b['id'] as num?)?.toInt() ?? 0));
        final puntos = paradasValidas
            .map((p) => LatLng((p['latitud'] as num).toDouble(), (p['longitud'] as num).toDouble()))
            .toList();
        setState(() {
          paradasRutaSeleccionada = paradasValidas;
          puntosRutaSeleccionada = puntos;
          cargandoRuta = false;
          _usandoCacheParadas = true;
          _ultimaSyncParadas = cached.ts;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sin conexión: usando caché de paradas')),
        );
        return;
      }
      if (!mounted) return;
      setState(() {
        cargandoRuta = false;
        _errorSinCache = true;
        _mensajeEstado = 'Sin conexión y sin respaldo guardado para esta ruta.';
       });
    }
  }

  Future<void> cargarRutas() async {
    setState(() { cargando = true; errorMsg = null; });
    try {
      final res = await http.get(Uri.parse('$apiBaseUrl/rutas/'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        await _guardarCacheConTimestamp('cache_rutas_lista', res.body);
        final cuerpo = jsonDecode(res.body) as Map<String, dynamic>;
        final data = (cuerpo['rutas'] as List<dynamic>?) ?? [];
        if (!mounted) return;
        setState(() { rutas = data; cargando = false; _usandoCacheRutas = false; _ultimaSyncRutas = DateTime.now().toIso8601String(); });
      } else {
        final cached = await _leerCacheConTimestamp('cache_rutas_lista');
        if (cached.json != null && mounted) {
          final decoded = jsonDecode(cached.json!);
          final data = decoded is Map
              ? ((decoded['rutas'] as List<dynamic>?) ?? [])
              : (decoded as List<dynamic>);
          setState(() { rutas = data; cargando = false; errorMsg = null; _usandoCacheRutas = true; _ultimaSyncRutas = cached.ts; });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Mostrando rutas guardadas')),
          );
          return;
        }
        if (!mounted) return;
        setState(() {
          cargando = false;
          errorMsg = 'Error al cargar rutas (${res.statusCode})';
        });
      }
    } catch (e) {
      final cached = await _leerCacheConTimestamp('cache_rutas_lista');
      if (cached.json != null && mounted) {
        final decoded = jsonDecode(cached.json!);
        final data = decoded is Map
            ? ((decoded['rutas'] as List<dynamic>?) ?? [])
            : (decoded as List<dynamic>);
        setState(() { rutas = data; cargando = false; errorMsg = null; _usandoCacheRutas = true; _ultimaSyncRutas = cached.ts; });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sin conexi\u00f3n: usando rutas en cach\u00e9')),
        );
        return;
      }
      if (!mounted) return;
      setState(() {
        cargando = false;
        errorMsg = 'Error de conexion: $e';
      });
    }
  }
  Future<void> _obtenerUbicacionUsuario({bool centrarMapa = true}) async {
    setState(() {
      _cargandoUbicacion = true;
    });

    try {
      final bool servicioActivo = await Geolocator.isLocationServiceEnabled();
      if (!servicioActivo) {
        if (!mounted) return;
        setState(() {
          _cargandoUbicacion = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Activa el GPS / ubicación del teléfono')),
        );
        return;
      }

      LocationPermission permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }

      if (permiso == LocationPermission.denied ||
          permiso == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _cargandoUbicacion = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permiso de ubicación denegado')),
        );
        return;
      }

      Position? pos = await Geolocator.getLastKnownPosition();

      pos ??= await Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 5,
        ),
      ).first.timeout(const Duration(seconds: 15));
      
      final LatLng actual = LatLng(pos.latitude, pos.longitude);
      if (!mounted) return;
      setState(() {
        _ubicacionUsuario = actual;
        _cargandoUbicacion = false;
      });

      if (centrarMapa) {
        _mapController.move(actual, 15.0);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargandoUbicacion = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo obtener ubicación: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rutas Monterrey'),
        actions: [
          IconButton(
            onPressed: () {
              setState(() => _avisoTilesSinRed = false);
              cargarRutas ();
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_usandoCacheRutas || _usandoCacheParadas)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                'Modo sin conexión · Última sync: ${(_ultimaSyncParadas ?? _ultimaSyncRutas) ?? 'sin fecha'}',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          if (_errorSinCache && _mensajeEstado.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _mensajeEstado,
                      style: const TextStyle(fontSize: 12, color: Colors.redAccent),
                    ),
                  ),
                  if (rutaSeleccionadaId != null)
                    TextButton(
                      onPressed: () => cargarDetalleRuta(rutaSeleccionadaId!),
                      child: const Text('Reintentar'),
                    ),
             ],
          ),
        ),
          Builder(
            builder: (context) {
              final cercana = _paradaMasCercana();
              if (cercana == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Text(
                  'Parada más cercana: ${cercana.parada['nombre'] ?? 'Parada'} · '
                  '${cercana.metros >= 1000 ? '${(cercana.metros / 1000).toStringAsFixed(1)} km' : '${cercana.metros.round()} m'}',
                  style: const TextStyle(fontSize: 12),
                ),
              );
            },
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: const MapOptions(
                    initialCenter: monterreyCenter,
                    initialZoom: 12,
                  ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.rutas_monterrey_app',
                  errorTileCallback: (tile, error, stackTrace) {
                    if (!mounted || _avisoTilesSinRed) return;
                    setState(() => _avisoTilesSinRed = true);
                  },
                ),
                if (puntosRutaSeleccionada.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: puntosRutaSeleccionada,
                        strokeWidth: 4,
                        color: Colors.blue,
                     ),
                   ],
                 ),
                MarkerLayer(
                  markers: paradasRutaSeleccionada
                      .where((parada) =>
                          parada['latitud'] != null && parada['longitud'] != null )
                      .map((parada) {
                        final double lat = (parada['latitud'] as num).toDouble();
                        final double lng = (parada['longitud'] as num).toDouble();
                        final String nombreParada =
                          (parada['nombre'] ?? parada['nombre_parada'] ?? 'Parada').toString();

                    return Marker(
                          point: LatLng(lat, lng),
                          width: 38,
                          height: 38,
                          child: GestureDetector(
                            onTap:() {
                              showModalBottomSheet(
                                context: context,
                                builder: (_) => Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        nombreParada,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text('Lat: $lat, Lng: $lng'),
                                    ],
                                  ),
                                ),
                              );
                            },
                            child: const Icon(
                              Icons.location_on,
                              color: Colors.red,
                              size: 32,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  if (_ubicacionUsuario != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _ubicacionUsuario!,
                          width: 44,
                          height: 44,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.25),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: Colors.blue,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2.5),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                 ],
                ), 
                if (_avisoTilesSinRed)
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Material(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Sin conexión para descargar mapas; se muestran rutas y paradas guardadas.',
                                style: TextStyle(color: Colors.white, fontSize: 12),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, color: Colors.white, size: 18),
                              onPressed: () => setState(() => _avisoTilesSinRed = false),
                            ),
                          if (_ubicacionUsuario != null)
                            Positioned(
                              right: 12,
                              bottom: 16,
                              child: FloatingActionButton.small(
                                onPressed: () {
                                 _mapController.move(_ubicacionUsuario!, 15);
                              },
                              child: const Icon(Icons.my_location),
                            ),
                          ), 

                            IconButton(
                              icon: const Icon(Icons.close, color: Colors.white, size: 18),
                              onPressed: () => setState(() => _avisoTilesSinRed = false),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),     
              ],
            ),
          ),
          if (cargandoRuta) const LinearProgressIndicator(minHeight: 3),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _busquedaController,
              decoration: InputDecoration(
                hintText: 'Buscar ruta (ej. Apodaca, Centro)...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _textoBusqueda.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _busquedaController.clear();
                          setState(() => _textoBusqueda = '');
                        },
                      )
                    : null,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onChanged: (valor) {
                setState(() => _textoBusqueda = valor.trim().toLowerCase());
              },
            ),
          ),
          if (rutaSeleccionadaId != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.directions_bus, color: Colors.blue, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Paradas cargadas: ${paradasRutaSeleccionada.length}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        rutaSeleccionadaId = null;
                        puntosRutaSeleccionada = [];
                        paradasRutaSeleccionada = [];
                        _errorSinCache = false;
                        _mensajeEstado = '';
                      });
                    },
                    child: const Text('Limpiar'),
                  ),
                ],
              ),
            ),
          Builder(
            builder: (context) {
              final List<dynamic> rutasFiltradas = _textoBusqueda.isEmpty
                  ? rutas
                  : rutas.where((item) {
                      final ruta = item as Map<String, dynamic>;
                      final nombre =
                          (ruta['nombre_ruta'] ?? '').toString().toLowerCase();
                      final desc =
                          (ruta['descripcion'] ?? '').toString().toLowerCase();
                      return nombre.contains(_textoBusqueda) ||
                          desc.contains(_textoBusqueda);
                    }).toList();
                    final List<dynamic> rutasOrdenadas = List<dynamic>.from(rutasFiltradas)
                      ..sort((a, b) {
                        final mapA = a as Map<String, dynamic>;
                        final mapB = b as Map<String, dynamic>;
                        final idA = (mapA['id'] as num?)?.toInt() ?? -1;
                        final idB = (mapB['id'] as num?)?.toInt() ?? -1;
                        final favA = _rutasFavoritas.contains(idA) ? 0 : 1;
                        final favB = _rutasFavoritas.contains(idB) ? 0 : 1;
                        if (favA != favB) return favA.compareTo(favB);
                        final nomA = (mapA['nombre_ruta'] ?? '').toString().toLowerCase();
                        final nomB = (mapB['nombre_ruta'] ?? '').toString().toLowerCase();
                        return nomA.compareTo(nomB);
                      });

              return Container(
                padding: const EdgeInsets.all(12),
                constraints: const BoxConstraints(maxHeight: 200),
                child: cargando
                    ? const Center(child: CircularProgressIndicator())
                    : errorMsg != null
                        ? Text(
                            errorMsg!,
                            style: const TextStyle(color: Colors.red),
                          )
                        : rutasFiltradas.isEmpty
                            ? const Center(
                              child: Text(
                                'No se encontraron rutas con ese nombre.',
                                style: TextStyle(color: Colors.grey),
                               ),
                              )
                            : ListView.builder(
                                itemCount: rutasOrdenadas.length,
                                itemBuilder: (context, index) {
                                  final ruta = rutasOrdenadas[index]
                                      as Map<String, dynamic>;
                                  final int id = ruta['id'] as int;
                                  final String nombre =
                                      ruta['nombre_ruta']?.toString() ??
                                          'Ruta sin nombre';
                                  final String descripcion =
                                      ruta['descripcion']?.toString() ??
                                          'Sin descripcion';
                                  final bool seleccionada =
                                      rutaSeleccionadaId == id;
                                  final int rutaId = (ruta['id'] as num).toInt();
                                  final bool esFavorita = _rutasFavoritas.contains(rutaId);

                                  return ListTile(
                                    selected: seleccionada,
                                    title: Text(nombre),
                                    subtitle: Text(descripcion),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: Icon(
                                            esFavorita ? Icons.star : Icons.star_border,
                                            color: esFavorita ? Colors.amber : null,
                                          ),
                                          onPressed: () => _alternarFavorita(id),
                                        ),
                                        if (seleccionada) const Icon(Icons.check_circle),
                                      ],
                                    ),                                       
                                    onTap: () {
                                      cargarDetalleRuta(id);
                                    },
                                   );
                                  },
                                 ),
              );
            },
          ),

        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _cargandoUbicacion
            ? null
            : () => _obtenerUbicacionUsuario(centrarMapa: true),
        child: _cargandoUbicacion
            ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
           : const Icon(Icons.my_location),
      ),  
    );
  }

  Future<void> _guardarCacheConTimestamp(String clave, String cuerpo) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(clave, cuerpo);
    await prefs.setString('${clave}_ts', DateTime.now().toIso8601String());
  }

  Future<({String? json, String? ts})> _leerCacheConTimestamp(String clave) async {
    final prefs = await SharedPreferences.getInstance();
    return (
      json: prefs.getString(clave),
      ts: prefs.getString('${clave}_ts'),
    );
  }

  String _claveCacheRuta(String rutaId) => 'cache_ruta_detalle_$rutaId';

  Future<void> _guardarDetalleRutaCache(String rutaId, String jsonBody) async {
    await _guardarCacheConTimestamp(_claveCacheRuta(rutaId), jsonBody);
  }

  Future<({String? json, String? ts})> _leerDetalleRutaCache(String rutaId) async {
    return _leerCacheConTimestamp(_claveCacheRuta(rutaId));
  }

Set<int> _rutasFavoritas = <int>{};
static const String _claveFavoritas = 'rutas_favoritas_ids';

Future<void> _cargarFavoritas() async {
  final prefs = await SharedPreferences.getInstance();
  final guardadas = prefs.getStringList(_claveFavoritas) ?? <String>[];
  if (!mounted) return;
  setState(() {
    _rutasFavoritas = guardadas.map(int.tryParse).whereType<int>().toSet();
  });
}

Future<void> _alternarFavorita(int rutaId) async {
  final prefs = await SharedPreferences.getInstance();
  setState(() {
    if (_rutasFavoritas.contains(rutaId)) {
      _rutasFavoritas.remove(rutaId);
    } else {
      _rutasFavoritas.add(rutaId);
    }
  });
  await prefs.setStringList(
    _claveFavoritas,
    _rutasFavoritas.map((id) => id.toString()).toList(),
  );
 }

 double _distanciaMetros(LatLng a, LatLng b) {
    const double radioTierra = 6371000.0;
    final double dLat = (b.latitude - a.latitude) * (pi / 180.0);
    final double dLon = (b.longitude - a.longitude) * (pi / 180.0);
    final double lat1 = a.latitude * (pi / 180.0);
    final double lat2 = b.latitude * (pi / 180.0);

    final double h = pow(sin(dLat / 2), 2) +
        cos(lat1) * cos(lat2) * pow(sin(dLon / 2), 2);
    return 2 * radioTierra * asin(sqrt(h.clamp(0.0, 1.0)));
  }

  ({Map<String, dynamic> parada, double metros})? _paradaMasCercana() {
    final origen = _ubicacionUsuario;
    if (origen == null || paradasRutaSeleccionada.isEmpty) return null;

    Map<String, dynamic>? mejorParada;
    double mejorDistancia = double.infinity;

    for (final parada in paradasRutaSeleccionada) {
      final lat = (parada['latitud'] as num?)?.toDouble();
      final lon = (parada['longitud'] as num?)?.toDouble();
      if (lat == null || lon == null) continue;

      final d = _distanciaMetros(origen, LatLng(lat, lon));
      if (d < mejorDistancia) {
        mejorDistancia = d;
        mejorParada = parada;
      }
    }

    if (mejorParada == null) return null;
    return (parada: mejorParada, metros: mejorDistancia);
  }
}
