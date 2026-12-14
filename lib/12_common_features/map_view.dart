/// A ready map with markers, built on `flutter_map` + OpenStreetMap tiles —
/// **no API key, no billing account**, every platform including the web.
/// Tap a marker → [onMarkerTap]; tap the map → [onMapTap] (pick a location).
/// Pairs with `location_service.dart` (`GeoPoint`, current position,
/// `nearestPlaces`).
///
/// ```dart
/// AppMapView(
///   center: const GeoPoint(24.8607, 67.0011),
///   markers: [
///     for (final c in clinics)
///       MapMarker(id: c.id, point: GeoPoint(c.lat, c.lng), label: c.name),
///   ],
///   userLocation: myPosition,                      // optional blue dot
///   onMarkerTap: (m) => openClinic(m.id),
///   userAgentPackageName: 'com.team.app',          // required by OSM policy
/// )
/// ```
///
/// **Tile usage.** The public OSM server is for light use (demos, a
/// competition); it requires an identifying user agent (set
/// [userAgentPackageName]) and attribution (shown). For production traffic
/// use a tile provider (MapTiler, Stadia, Thunderforest) via [tileUrl].
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'location_service.dart';

@immutable
class MapMarker {
  const MapMarker({
    required this.id,
    required this.point,
    this.label,
    this.color,
    this.icon = Icons.location_on,
  });

  final String id;
  final GeoPoint point;

  /// Used for the tooltip and accessibility label.
  final String? label;
  final Color? color;
  final IconData icon;
}

LatLng toLatLng(GeoPoint p) => LatLng(p.latitude, p.longitude);
GeoPoint toGeoPoint(LatLng p) => GeoPoint(p.latitude, p.longitude);

class AppMapView extends StatelessWidget {
  const AppMapView({
    super.key,
    required this.center,
    this.markers = const [],
    this.zoom = 13,
    this.userLocation,
    this.onMarkerTap,
    this.onMapTap,
    this.controller,
    this.userAgentPackageName = 'com.example.app',
    this.tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    this.attribution = '© OpenStreetMap contributors',
  });

  final GeoPoint center;
  final List<MapMarker> markers;
  final double zoom;
  final GeoPoint? userLocation;
  final ValueChanged<MapMarker>? onMarkerTap;

  /// For "pick a location" flows.
  final ValueChanged<GeoPoint>? onMapTap;

  /// Move the camera: `controller.move(toLatLng(point), 15)`.
  final MapController? controller;
  final String userAgentPackageName;
  final String tileUrl;
  final String attribution;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: toLatLng(center),
        initialZoom: zoom,
        onTap: onMapTap == null
            ? null
            : (_, latLng) => onMapTap!(toGeoPoint(latLng)),
      ),
      children: [
        TileLayer(urlTemplate: tileUrl, userAgentPackageName: userAgentPackageName),
        MarkerLayer(
          markers: [
            if (userLocation != null)
              Marker(
                point: toLatLng(userLocation!),
                width: 22,
                height: 22,
                child: Semantics(
                  label: 'Your location',
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.blue,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                  ),
                ),
              ),
            for (final marker in markers)
              Marker(
                point: toLatLng(marker.point),
                width: 44,
                height: 44,
                alignment: Alignment.topCenter,
                child: Semantics(
                  button: onMarkerTap != null,
                  label: marker.label ?? 'Map marker',
                  child: Tooltip(
                    message: marker.label ?? '',
                    child: GestureDetector(
                      onTap: onMarkerTap == null ? null : () => onMarkerTap!(marker),
                      child: Icon(
                        marker.icon,
                        size: 40,
                        color: marker.color ?? scheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        SimpleAttributionLayer.singleLink(text: attribution),
      ],
    );
  }
}
