import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/alert_models.dart';
import '../services/location_service.dart';
import '../state/alerts_provider.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  bool _ready = false;
  LatLng? _me;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  Future<void> _locate() async {
    final p = await LocationService.current();
    if (!mounted) return;
    setState(() => _me = p);
    if (_ready) _map.move(p, 15);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AlertsProvider>();
    final alerts = provider.visible;

    CityAlert? selected;
    for (final a in alerts) {
      if (a.id == _selectedId) selected = a;
    }
    selected ??= alerts.isNotEmpty ? alerts.first : null;

    return Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: LocationService.fallback,
            initialZoom: 14.5,
            onMapReady: () {
              _ready = true;
              if (_me != null) _map.move(_me!, 15);
            },
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'dz.ummto.safecity',
            ),
            MarkerLayer(
              markers: [
                if (_me != null)
                  Marker(
                    point: _me!,
                    width: 40,
                    height: 40,
                    child: Center(
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppColors.blue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                                color: AppColors.blue.withOpacity(.25), spreadRadius: 8)
                          ],
                        ),
                      ),
                    ),
                  ),
                for (final a in alerts)
                  Marker(
                    point: LatLng(a.lat, a.lng),
                    width: 48,
                    height: 48,
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedId = a.id),
                      child: _PinMarker(a.category,
                          big: a.id == selected?.id, camera: a.isCamera),
                    ),
                  ),
              ],
            ),
          ],
        ),

        // Barre de recherche + filtres
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AppCard(
                          radius: 26,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: SizedBox(
                            height: 48,
                            child: TextField(
                              onChanged: provider.setQuery,
                              style: const TextStyle(fontSize: 13),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: 'Rechercher une alerte, une rue…',
                                hintStyle:
                                    TextStyle(fontSize: 13, color: AppColors.muted),
                                icon: Icon(Icons.search_rounded,
                                    color: AppColors.muted, size: 20),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _locate,
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                  color: AppColors.navy.withOpacity(.12),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5))
                            ],
                          ),
                          child: const Icon(Icons.my_location_rounded,
                              color: AppColors.navy, size: 22),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        AppChip('Tous',
                            selected: provider.filter == null,
                            onTap: () => provider.setFilter(null)),
                        for (final c in AlertCategory.values.where((c) => c != AlertCategory.autre))
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: AppChip(c.label,
                                selected: provider.filter == c,
                                onTap: () => provider.setFilter(c)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Carte de prévisualisation de l'alerte sélectionnée
        Positioned(
          left: 14,
          right: 14,
          bottom: navInset(context) + 4,
          child: selected == null
              ? const AppCard(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('Aucune alerte ne correspond à votre recherche.',
                        style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  ),
                )
              : _PreviewCard(alert: selected),
        ),
      ],
    );
  }
}

class _PinMarker extends StatelessWidget {
  const _PinMarker(this.category, {this.big = false, this.camera = false});
  final AlertCategory category;
  final bool big;

  /// Alerte détectée automatiquement par l'IA : petit badge « vidéo ».
  final bool camera;

  @override
  Widget build(BuildContext context) {
    final size = big ? 36.0 : 30.0;
    return Align(
      alignment: Alignment.center,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Transform.rotate(
            angle: -math.pi / 4,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: category.color,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(size / 2),
                  topRight: Radius.circular(size / 2),
                  bottomRight: Radius.circular(size / 2),
                ),
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: const [
                  BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 3))
                ],
              ),
              child: Transform.rotate(
                angle: math.pi / 4,
                child: Icon(category.icon, color: Colors.white, size: size * .5),
              ),
            ),
          ),
          if (camera)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Icon(Icons.videocam, color: Colors.white, size: 10),
              ),
            ),
        ],
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.alert});
  final CityAlert alert;

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: () => context.push('/alert/${alert.id}'),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: LinearGradient(colors: [
                  alert.category.color.withOpacity(.45),
                  alert.category.color,
                ]),
              ),
              child: Icon(alert.category.icon, color: Colors.white, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(alert.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  Text(alert.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      StatusBadge(alert.status),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text('${alert.confirmations} confirmations',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      );
}
