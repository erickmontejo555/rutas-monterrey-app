import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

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

  @override
  void initState() {
    super.initState();
    cargarRutas();
    _obtenerUbicacionUsuario(centrarMapa: false);
  }

  @override
  void dispose() {
    _busquedaController.dispose();
    super.dispose();
  }

  Future<void> cargarDetalleRuta(int rutaId) async {
    setState(() {
      rutaSeleccionadaId = rutaId;
      cargandoRuta = true;
    });

    try {
      final res = await http.get(
        Uri.parse('$apiBaseUrl/rutas/$rutaId/parada'),
      );

      if (res.statusCode == 200) {
        final Map<String, dynamic> detalle =
            jsonDecode(res.body) as Map<String, dynamic>;
        final List<dynamic> paradasJson =
            (detalle['paradas'] as List<dynamic>?) ?? [];

        final List<Map<String, dynamic>> paradasValidas = paradasJson
            .whereType<Map<String, dynamic>>()
            .where((item) => item['latitud'] != null && item['longitud'] != null)
            .toList()
          ..sort((a, b) {
            final int idA = (a['id'] as num?)?.toInt() ?? 0;
            final int idB = (b['id'] as num?)?.toInt() ?? 0;
            return idA.compareTo(idB);
          });

        final List<LatLng> puntos = paradasValidas
            .map((map) => LatLng(
                  (map['latitud'] as num).toDouble(),
                  (map['longitud'] as num).toDouble(),
                ))
            .toList();

        if (!mounted) return;
        setState(() {
          puntosRutaSeleccionada = puntos;
          paradasRutaSeleccionada = paradasValidas;
          cargandoRuta = false;
        });

        if (puntos.isNotEmpty) {
          _mapController.move(puntos.first, 14.0);
        }
      } else {
        if (!mounted) return;
        setState(() {
          cargandoRuta = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        cargandoRuta = false;
      });
    }
  }
  Future<void> cargarRutas() async {
    setState(() {
      cargando = true;
      errorMsg = null;
    });

    try {
      final res = await http.get(Uri.parse('$apiBaseUrl/rutas/'));
      if (res.statusCode == 200) {
        final Map<String, dynamic> cuerpo =
            jsonDecode(res.body) as Map<String, dynamic>;
        final List<dynamic> data = (cuerpo['rutas'] as List<dynamic>?) ?? [];
        if (!mounted) return;
        setState(() {
          rutas = data;
          cargando = false;
        });
      } else{
        if (!mounted) return;
        setState(() {
          cargando = false;
          errorMsg = 'Error al cargar rutas (${res.statusCode})';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        cargando = false;
        errorMsg = 'Error de conexion: $e';
      });
    }
  }
  LatLng? _ubicacionUsuario;
  bool _cargandoUbicacion = false;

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
          const SnackBar(content: Text('Activa el GPS / ubicaciÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â³n del telÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â©fono')),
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
          const SnackBar(content: Text('Permiso de ubicaciÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â³n denegado')),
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
        SnackBar(content: Text('No se pudo obtener ubicaciÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â³n: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rutas Monterrey'),
        actions: [
          IconButton(onPressed: cargarRutas, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              mapController: _mapController,
              options: const MapOptions(
                initialCenter: monterreyCenter,
                initialZoom: 12,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.rutas_monterrey_app',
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
          ),
          if (cargandoRuta) const LinearProgressIndicator(minHeight: 3),

          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _busquedaController,
              decoration: InputDecoration(
                hintText: 'Buscar ruta por nombre o destino...',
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
                setState(() {
                  _textoBusqueda = valor.trim().toLowerCase();
                });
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
                                itemCount: rutasFiltradas.length,
                                itemBuilder: (context, index) {
                                  final ruta = rutasFiltradas[index]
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

                                  return ListTile(
                                    selected: seleccionada,
                                    title: Text(nombre),
                                    subtitle: Text(descripcion),
                                    trailing: seleccionada
                                        ? const Icon(Icons.check_circle)
                                        : null,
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
}
