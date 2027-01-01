import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

void main() => runApp(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: CampusNavigator(),
    ));

class MapNode {
  final String id;
  final String name;
  final String type; // "gate", "destination", "junction", "toilet", or "canteen"
  final int floor;
  final String floorMessage;
  final LatLng position;

  MapNode({
    required this.id,
    required this.name,
    required this.type,
    required this.floor,
    required this.floorMessage,
    required this.position,
  });
}

class MapEdge {
  final String fromId;
  final String toId;
  final List<LatLng> points; // Coordinates from -> to
  final double distanceMeters;

  MapEdge({
    required this.fromId,
    required this.toId,
    required this.points,
    required this.distanceMeters,
  });
}

class CampusNavigator extends StatefulWidget {
  const CampusNavigator({super.key});

  @override
  State<CampusNavigator> createState() => _CampusNavigatorState();
}

class _CampusNavigatorState extends State<CampusNavigator> {
  // Your live GitHub Raw GeoJSON URL
  final String geoJsonUrl =
      'https://raw.githubusercontent.com/hksma-dev/ousl-app/refs/heads/main/ousl_paths.json';

  final MapController _mapController = MapController();
  final FlutterTts _tts = FlutterTts();
  final Distance _distance = const Distance();

  static const LatLng _campusCenter = LatLng(6.8830, 79.8864);

  // Hardcoded OUSL campus boundary so the spotlight loads instantly
  final List<LatLng> _campusBoundary = const [
    LatLng(6.8837324, 79.8867956),
    LatLng(6.8832645, 79.8867571),
    LatLng(6.8831409, 79.88676),
    LatLng(6.882982, 79.886766),
    LatLng(6.8828849, 79.8867956),
    LatLng(6.8828937, 79.8867007),
    LatLng(6.8829025, 79.8865762),
    LatLng(6.8829172, 79.8864221),
    LatLng(6.8829114, 79.8862206),
    LatLng(6.8828554, 79.8860279),
    LatLng(6.8827936, 79.8858915),
    LatLng(6.8826406, 79.885604),
    LatLng(6.8825818, 79.8854558),
    LatLng(6.8825523, 79.8851861),
    LatLng(6.88257, 79.884451),
    LatLng(6.8825759, 79.8834017),
    LatLng(6.8832851, 79.8834521),
    LatLng(6.8839178, 79.8832979),
    LatLng(6.8846652, 79.8831142),
    LatLng(6.8852832, 79.8828948),
    LatLng(6.8854039, 79.8829067),
    LatLng(6.8858394, 79.8825036),
    LatLng(6.8857746, 79.8823583),
    LatLng(6.8866486, 79.8821034),
    LatLng(6.8866133, 79.8812853),
    LatLng(6.8866898, 79.8807251),
    LatLng(6.8869782, 79.8808851),
    LatLng(6.8871371, 79.8807399),
    LatLng(6.8873843, 79.880811),
    LatLng(6.8876021, 79.8807814),
    LatLng(6.8877139, 79.8807251),
    LatLng(6.8879405, 79.8806539),
    LatLng(6.8880464, 79.8806095),
    LatLng(6.8880965, 79.8804968),
    LatLng(6.8881641, 79.8802983),
    LatLng(6.8882112, 79.8801589),
    LatLng(6.887967, 79.8798062),
    LatLng(6.8878699, 79.8796373),
    LatLng(6.8877316, 79.8791719),
    LatLng(6.8882524, 79.8791067),
    LatLng(6.8886232, 79.8790948),
    LatLng(6.8887056, 79.8791215),
    LatLng(6.8887468, 79.8796165),
    LatLng(6.8887203, 79.8799959),
    LatLng(6.8886379, 79.8804435),
    LatLng(6.8885555, 79.8808407),
    LatLng(6.8889557, 79.8809889),
    LatLng(6.8889116, 79.8810749),
    LatLng(6.8885261, 79.8809385),
    LatLng(6.8884702, 79.8811667),
    LatLng(6.8880464, 79.8819344),
    LatLng(6.8877639, 79.8823287),
    LatLng(6.8871106, 79.8828148),
    LatLng(6.886475, 79.8832298),
    LatLng(6.8857805, 79.8836447),
    LatLng(6.8848447, 79.8841605),
    LatLng(6.8843916, 79.8844302),
    LatLng(6.8842797, 79.8844747),
    LatLng(6.8840208, 79.8848482),
    LatLng(6.8838972, 79.8854291),
    LatLng(6.8838001, 79.8860012),
    LatLng(6.8837353, 79.8867808),
    LatLng(6.8837324, 79.8867956),
  ];

  final Map<String, MapNode> _nodes = {};
  final List<MapEdge> _edges = [];
  MapNode? _selectedDestination;
  MapNode? _nearestNode;
  List<LatLng> _activeRoutePoints = [];

  LatLng? _currentLocation;
  bool _isNavigating = false;
  bool _hasArrived = false;
  String _statusBanner = '';
  String _lastUpdated = '';

  // Developer info loaded from JSON
  String _developerName = '';
  String _developerDepartment = '';

  @override
  void initState() {
    super.initState();
    _initTts();
    _loadGeoJson();
    _startLocationTracking();
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.65); // Faster (0.5 is normal, max is 1.0)
      await _tts.setPitch(0.9); // Slightly lower pitch

      // Try to pick a male English voice if the device/browser has one
      final voices = await _tts.getVoices;
      if (voices is List) {
        final maleKeywords = [
          'male',
          'david',
          'mark',
          'daniel',
          'george',
          'james',
          'guy',
          'en-us-x-iom',
          'en-gb-x-rjs',
        ];

        for (final voice in voices) {
          if (voice is Map) {
            final name = (voice['name'] ?? '').toString().toLowerCase();
            final locale = (voice['locale'] ?? '').toString().toLowerCase();
            if (locale.startsWith('en') &&
                maleKeywords.any((k) => name.contains(k))) {
              await _tts.setVoice({
                'name': voice['name'].toString(),
                'locale': voice['locale'].toString(),
              });
              break;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('TTS init error (normal on some browsers): $e');
    }
  }

  Future<void> _speak(String message) async {
    try {
      await _tts.stop();
      await _tts.speak(message);
    } catch (e) {
      debugPrint('TTS speak error: $e');
    }
  }

  // 1. Load Nodes, Edges, DB update date, and Developer info from GitHub
  Future<void> _loadGeoJson() async {
    try {
      final response = await http.get(Uri.parse(geoJsonUrl));
      if (response.statusCode != 200) {
        setState(() =>
            _statusBanner = 'Failed to load paths (${response.statusCode})');
        return;
      }

      final data = jsonDecode(response.body);

      // Checks both top-level `last_updated` and nested `metadata.last_updated`
      final String updatedDate = (data['last_updated'] ??
              data['metadata']?['last_updated'] ??
              '')
          .toString();

      // Load developer name & department from JSON
      final dev = data['developer'] ?? data['about'] ?? {};
      final String devName = (dev['name'] ?? '').toString();
      final String devDept = (dev['department'] ?? '').toString();

      final Map<String, MapNode> loadedNodes = {};
      final List<MapEdge> loadedEdges = [];

      for (var feature in data['features']) {
        final props = feature['properties'] ?? {};
        final geom = feature['geometry'];
        final String geomType = geom['type'];

        if (geomType == 'Point') {
          final coords = geom['coordinates'] as List;
          final pos = LatLng(
            (coords[1] as num).toDouble(),
            (coords[0] as num).toDouble(),
          );
          final id = props['id']?.toString() ?? '';
          if (id.isEmpty) continue;

          loadedNodes[id] = MapNode(
            id: id,
            name: (props['name'] ?? id).toString(),
            type: (props['type'] ?? 'destination').toString().toLowerCase(),
            floor: (props['floor'] ?? 0) is int
                ? props['floor']
                : int.tryParse(props['floor'].toString()) ?? 0,
            floorMessage:
                (props['floor_message'] ?? props['note'] ?? '').toString(),
            position: pos,
          );
        } else if (geomType == 'LineString') {
          final coords = geom['coordinates'] as List;
          final points = coords
              .map((c) => LatLng(
                    (c[1] as num).toDouble(),
                    (c[0] as num).toDouble(),
                  ))
              .toList();

          double totalDist = 0;
          for (int i = 0; i < points.length - 1; i++) {
            totalDist +=
                _distance.as(LengthUnit.Meter, points[i], points[i + 1]);
          }

          loadedEdges.add(MapEdge(
            fromId: props['from'].toString(),
            toId: props['to'].toString(),
            points: points,
            distanceMeters: totalDist,
          ));
        }
      }

      setState(() {
        _lastUpdated = updatedDate;
        _developerName = devName;
        _developerDepartment = devDept;
        _nodes
          ..clear()
          ..addAll(loadedNodes);
        _edges
          ..clear()
          ..addAll(loadedEdges);
        if (_currentLocation != null) {
          _nearestNode = _findNearestNode(_currentLocation!);
        }
      });
    } catch (e) {
      debugPrint('Error loading GeoJSON: $e');
      setState(() => _statusBanner = 'Error loading map data');
    }
  }

  // Show Developer Info Popup
  void _showDeveloperInfo() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.info_outline, color: Colors.orange, size: 26),
            SizedBox(width: 8),
            Text('About'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Name: ${_developerName.isNotEmpty ? _developerName : "Not available"}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Department: ${_developerDepartment.isNotEmpty ? _developerDepartment : "Not available"}',
              style: const TextStyle(fontSize: 16),
            ),
            if (_lastUpdated.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'DB updated: $_lastUpdated',
                style: const TextStyle(fontSize: 13, color: Colors.black54),
              ),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // 2. Track live GPS position & update nearest node
  Future<void> _startLocationTracking() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        setState(() => _statusBanner = 'Location permission denied');
        return;
      }

      Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 2,
        ),
      ).listen((Position pos) {
        final newPos = LatLng(pos.latitude, pos.longitude);
        setState(() {
          _currentLocation = newPos;
          _nearestNode = _findNearestNode(newPos);
        });

        if (_isNavigating && _selectedDestination != null && !_hasArrived) {
          _checkArrival(newPos, _selectedDestination!);
        }
      });
    } catch (e) {
      debugPrint('Location error: $e');
      setState(() => _statusBanner = 'GPS unavailable in browser');
    }
  }

  // 3. Find nearest node to the user's GPS location (ignore toilets)
  MapNode? _findNearestNode(LatLng userPos) {
    MapNode? nearest;
    double minDist = double.infinity;

    for (var node in _nodes.values) {
      if (node.type == 'toilet') continue;

      final d = _distance.as(LengthUnit.Meter, userPos, node.position);
      if (d < minDist) {
        minDist = d;
        nearest = node;
      }
    }
    return nearest;
  }

  // 4. Dijkstra's shortest path through junctions
  List<LatLng> _computeShortestRoute(String startId, String endId) {
    final dist = <String, double>{};
    final prevEdge = <String, MapEdge>{};
    final prevNode = <String, String>{};
    final unvisited = _nodes.keys.toSet();

    for (var id in unvisited) {
      dist[id] = double.infinity;
    }
    dist[startId] = 0;

    while (unvisited.isNotEmpty) {
      String? current;
      double best = double.infinity;
      for (var id in unvisited) {
        if (dist[id]! < best) {
          best = dist[id]!;
          current = id;
        }
      }
      if (current == null || current == endId) break;
      unvisited.remove(current);

      for (var edge in _edges) {
        String? neighbor;
        if (edge.fromId == current) neighbor = edge.toId;
        if (edge.toId == current) neighbor = edge.fromId;
        if (neighbor == null || !unvisited.contains(neighbor)) continue;

        final alt = dist[current]! + edge.distanceMeters;
        if (alt < dist[neighbor]!) {
          dist[neighbor] = alt;
          prevNode[neighbor] = current;
          prevEdge[neighbor] = edge;
        }
      }
    }

    final List<List<LatLng>> segments = [];
    String step = endId;
    while (prevEdge.containsKey(step)) {
      final edge = prevEdge[step]!;
      final parent = prevNode[step]!;
      final pts =
          edge.fromId == parent ? edge.points : edge.points.reversed.toList();
      segments.add(pts);
      step = parent;
    }

    final List<LatLng> fullPath = [];
    for (var seg in segments.reversed) {
      fullPath.addAll(seg);
    }
    return fullPath;
  }

  // 5. Start navigation
  void _startNavigation(MapNode destination) {
    if (_currentLocation == null) {
      _speak('Waiting for your GPS location.');
      setState(() => _statusBanner = 'Waiting for your GPS location...');
      return;
    }

    final nearest = _findNearestNode(_currentLocation!);
    if (nearest == null) return;

    final route = _computeShortestRoute(nearest.id, destination.id);
    setState(() {
      _nearestNode = nearest;
      _selectedDestination = destination;
      _activeRoutePoints = route;
      _isNavigating = true;
      _hasArrived = false;
      _statusBanner = 'Going from ${nearest.name} to ${destination.name}';
    });

    _speak('Navigation started from ${nearest.name} to ${destination.name}.');
    if (route.isNotEmpty) {
      final bounds = LatLngBounds.fromPoints(route);
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(60),
        ),
      );
    }
  }

  // 6. End navigation manually
  void _endNavigation() {
    _tts.stop();
    setState(() {
      _isNavigating = false;
      _hasArrived = false;
      _selectedDestination = null;
      _activeRoutePoints = [];
      _statusBanner = '';
    });
  }

  // 7. Detect arrival, speak message, and show popup if floor > 0 or note exists
  void _checkArrival(LatLng userPos, MapNode destination) {
    final double metersToEnd =
        _distance.as(LengthUnit.Meter, userPos, destination.position);

    if (metersToEnd <= 10.0) {
      _hasArrived = true;
      _isNavigating = false;

      if (destination.floor > 0 || destination.floorMessage.isNotEmpty) {
        final String floorText = destination.floorMessage.isNotEmpty
            ? destination.floorMessage
            : 'Go to floor ${destination.floor} and please ask nearby staff to find the exact location.';

        final String fullMessage =
            'You have reached ${destination.name}. $floorText';

        setState(() {
          _statusBanner = fullMessage;
        });

        _speak(fullMessage);

        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green, size: 28),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Arrived at ${destination.name}'),
                ),
              ],
            ),
            content: Text(
              floorText,
              style: const TextStyle(fontSize: 16),
            ),
            actions: [
              ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } else {
        final String fullMessage = 'You have reached ${destination.name}!';
        setState(() {
          _statusBanner = fullMessage;
        });
        _speak(fullMessage);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Exclude junctions and toilets from selectable destinations
    final allDestinations = _nodes.values
        .where((n) => n.type != 'junction' && n.type != 'toilet')
        .toList();

    // Hide the node the user is currently at from the destination picker
    final availableDestinations = allDestinations
        .where((n) => _nearestNode == null || n.id != _nearestNode!.id)
        .toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 2,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Image.asset(
            'assets/ousl_logo.png',
            fit: BoxFit.contain,
          ),
        ),
        title: const Text(
          'OUSL Navigator',
          style: TextStyle(
            color: Colors.orange,
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'About Developer',
            icon: const Icon(Icons.info_outline, color: Colors.orange),
            onPressed: _showDeveloperInfo,
          ),
        ],
      ),
      floatingActionButton: (_isNavigating || _hasArrived)
          ? null
          : FloatingActionButton(
              tooltip: 'Center on OUSL',
              onPressed: () {
                _mapController.move(_campusCenter, 17.5);
              },
              child: const Icon(Icons.my_location),
            ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _campusCenter,
              initialZoom: 17.5,
              minZoom: 10.0,
              maxZoom: 20.0,
              onPositionChanged: (camera, hasGesture) {
                if (!hasGesture) return;
                final distFromCampus = _distance.as(
                    LengthUnit.Meter, _campusCenter, camera.center);

                // If user drags more than 600m away, snap back to campus
                if (distFromCampus > 600) {
                  _mapController.move(_campusCenter, 17.5);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.ousl.navigator',
              ),
              // Spotlight overlay: dark outside, bright inside OUSL
              PolygonLayer(
                polygons: [
                  Polygon(
                    points: const [
                      LatLng(90, -180),
                      LatLng(90, 180),
                      LatLng(-90, 180),
                      LatLng(-90, -180),
                    ],
                    holePointsList: [_campusBoundary],
                    color: Colors.black.withOpacity(0.55),
                    borderColor: Colors.white70,
                    borderStrokeWidth: 2.0,
                  ),
                ],
              ),
              // Active shortest-path polyline
              if (_activeRoutePoints.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _activeRoutePoints,
                      color: Colors.blueAccent,
                      strokeWidth: 5.0,
                    ),
                  ],
                ),
              // Markers: Toilet & Canteen always visible; others only when selected
              MarkerLayer(
                markers: _nodes.values.where((node) {
                  final isAlwaysVisible =
                      node.type == 'toilet' || node.type == 'canteen';
                  final isSelected = _selectedDestination != null &&
                      node.id == _selectedDestination!.id;
                  return isAlwaysVisible || isSelected;
                }).map((node) {
                  Widget iconWidget;
                  if (node.type == 'toilet') {
                    iconWidget = Container(
                      decoration: BoxDecoration(
                        color: Colors.blue.shade700,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 4,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.wc,
                        color: Colors.white,
                        size: 20,
                      ),
                    );
                  } else if (node.type == 'canteen') {
                    iconWidget = Container(
                      decoration: BoxDecoration(
                        color: Colors.orange.shade700,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 4,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.restaurant,
                        color: Colors.white,
                        size: 20,
                      ),
                    );
                  } else {
                    iconWidget = const Icon(
                      Icons.location_pin,
                      color: Colors.redAccent,
                      size: 38,
                    );
                  }

                  return Marker(
                    point: node.position,
                    width: 40,
                    height: 40,
                    child: Tooltip(
                      message: node.name,
                      child: iconWidget,
                    ),
                  );
                }).toList(),
              ),
              // User's live walking-person icon
              if (_currentLocation != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _currentLocation!,
                      width: 38,
                      height: 38,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.blueAccent,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black38,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.directions_walk,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          // Destination Picker at TOP
          Positioned(
            top: 12,
            left: 16,
            right: 16,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.directions_walk),
              label: const Text('Choose Destination'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: availableDestinations.isEmpty
                  ? null
                  : () {
                      showModalBottomSheet(
                        context: context,
                        builder: (_) => ListView.builder(
                          itemCount: availableDestinations.length,
                          itemBuilder: (_, i) {
                            final node = availableDestinations[i];
                            return ListTile(
                              title: Text(node.name),
                              subtitle: Text(
                                node.floor == 0
                                    ? 'Ground Floor'
                                    : 'Floor ${node.floor}',
                              ),
                              trailing: const Icon(Icons.navigation),
                              onTap: () {
                                Navigator.pop(context);
                                _startNavigation(node);
                              },
                            );
                          },
                        ),
                      );
                    },
            ),
          ),
          // Bottom-left database updated date badge
          if (_lastUpdated.isNotEmpty)
            Positioned(
              left: 12,
              bottom: _statusBanner.isNotEmpty ? 84 : 16,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'DB updated: $_lastUpdated',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ),
          // Route / Arrival Message Banner + END button at BOTTOM
          if (_statusBanner.isNotEmpty)
            Positioned(
              bottom: 16,
              left: 12,
              right: 12,
              child: Card(
                color: _hasArrived ? Colors.green.shade700 : Colors.black87,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _statusBanner,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (_isNavigating || _hasArrived)
                        TextButton(
                          onPressed: _endNavigation,
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.redAccent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          child: const Text('End'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
