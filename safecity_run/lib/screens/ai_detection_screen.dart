import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/alert_models.dart';
import '../services/location_service.dart';
import '../state/alerts_provider.dart';
import '../state/auth_provider.dart';

/// Détection IA avec la caméra du téléphone.
/// Le téléphone envoie une image toutes les ~1,5 s au serveur, qui l'analyse (chute, bagarre,
/// attroupement…). Si un incident est détecté, une alerte part au service d'authenticité, qui la
/// vérifie avant de la transmettre à l'administration.
class AiDetectionScreen extends StatefulWidget {
  const AiDetectionScreen({super.key});

  @override
  State<AiDetectionScreen> createState() => _AiDetectionScreenState();
}

class _AiDetectionScreenState extends State<AiDetectionScreen> with WidgetsBindingObserver {
  static const _every = Duration(milliseconds: 1500);

  CameraController? _ctrl;
  String? _cameraError;
  bool _starting = true; // initialisation de la caméra en cours
  bool _running = false; // détection active
  bool _busy = false; // une image est en cours d'envoi
  Timer? _timer;

  LatLng _pos = LocationService.fallback;
  int _frames = 0;
  int _alertsSent = 0;
  int _persons = 0;
  DetectionResult? _last;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_initCamera);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _ctrl;
    if (state == AppLifecycleState.inactive) {
      // L'application passe en arrière-plan : on arrête la détection et on libère la caméra.
      if (c == null || !c.value.isInitialized) return;
      _timer?.cancel();
      if (mounted) {
        setState(() {
          _running = false;
          _ctrl = null;
        });
      }
      c.dispose();
    } else if (state == AppLifecycleState.resumed) {
      if (_ctrl == null && !_starting) _initCamera();
    }
  }

  Future<void> _initCamera() async {
    setState(() {
      _starting = true;
      _cameraError = null;
    });
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        if (mounted) {
          setState(() {
            _starting = false;
            _cameraError = 'Aucune caméra disponible sur cet appareil.';
          });
        }
        return;
      }
      final cam = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final ctrl = CameraController(
        cam,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await ctrl.initialize();
      try {
        await ctrl.setFlashMode(FlashMode.off);
      } catch (_) {
        // Certains appareils n'ont pas de flash : sans importance.
      }
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _ctrl = ctrl;
        _starting = false;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      final denied = e.code.toLowerCase().contains('denied') || e.code.toLowerCase().contains('access');
      setState(() {
        _starting = false;
        _cameraError = denied
            ? "L'accès à la caméra est refusé. Autorisez-le dans les réglages du téléphone, puis réessayez."
            : 'Caméra indisponible (${e.description ?? e.code}).';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _cameraError = 'Caméra indisponible sur cet appareil.';
      });
    }
  }

  Future<void> _start() async {
    if (_ctrl == null || _running) return;
    setState(() {
      _running = true;
      _error = null;
      _last = null;
    });
    // Position GPS (centre de Tizi-Ouzou si le GPS est indisponible ou refusé).
    final pos = await LocationService.current();
    if (!mounted) return;
    _pos = pos;
    _timer?.cancel();
    _timer = Timer.periodic(_every, (_) => _tick());
    _tick();
  }

  void _stop() {
    _timer?.cancel();
    if (mounted) setState(() => _running = false);
  }

  Future<void> _tick() async {
    final c = _ctrl;
    if (!_running || _busy || c == null || !c.value.isInitialized || c.value.isTakingPicture) return;
    _busy = true;
    final provider = context.read<AlertsProvider>();
    String? path;
    try {
      final shot = await c.takePicture();
      path = shot.path;
      final r = await provider.analyzeFrame(framePath: path, lat: _pos.latitude, lng: _pos.longitude);
      if (!mounted) return;
      setState(() {
        _frames++;
        if (r.error != null) {
          _error = r.error;
        } else if (r.result != null) {
          _error = null;
          _persons = r.result!.persons;
          if (r.result!.detected) {
            _last = r.result;
            if (!r.result!.deduplicated) _alertsSent++;
          }
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = "Impossible de capturer l'image. Réessayez.");
    } finally {
      _busy = false;
      if (path != null) {
        try {
          await File(path).delete(); // les images ne sont pas gardées sur le téléphone
        } catch (_) {}
      }
    }
  }

  void _back() {
    final home = context.read<AuthProvider>().homeRoute;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: _preview()),
          // Barre du haut
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
                child: Row(children: [
                  BackBar(label: 'Retour', color: Colors.white, onTap: _back),
                  const Spacer(),
                  _StatusPill(running: _running),
                ]),
              ),
            ),
          ),
          // Panneau du bas
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 18 + bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: _panel(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _preview() {
    final c = _ctrl;
    if (_starting) {
      return const Center(child: CircularProgressIndicator(color: AppColors.coral));
    }
    if (c == null || !c.value.isInitialized) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 160),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.videocam_off_outlined, color: Colors.white70, size: 46),
            const SizedBox(height: 12),
            Text(_cameraError ?? 'Caméra indisponible.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.5)),
            const SizedBox(height: 16),
            TextButton(
              onPressed: _initCamera,
              child: const Text('Réessayer', style: TextStyle(color: AppColors.coral)),
            ),
          ]),
        ),
      );
    }
    return Center(child: CameraPreview(c));
  }

  Widget _panel() {
    final last = _last;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Détection IA',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.navy)),
        const SizedBox(height: 4),
        Text(
          _running
              ? 'Analyse en cours · $_frames image${_frames > 1 ? 's' : ''} analysée${_frames > 1 ? 's' : ''}'
                  ' · $_persons personne${_persons > 1 ? 's' : ''} dans l\'image'
              : "Filmez la scène : l'IA repère chutes, bagarres, agressions et attroupements. "
                  "Toute alerte est vérifiée par le service d'authenticité avant d'être transmise à l'administration.",
          style: const TextStyle(fontSize: 11.5, height: 1.45, color: AppColors.muted),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          _Banner(text: _error!, color: AppColors.amber, icon: Icons.wifi_off_rounded),
        ],
        if (last != null) ...[
          const SizedBox(height: 10),
          _Banner(
            text: last.deduplicated
                ? '${last.label ?? 'Anomalie'} · incident déjà signalé (${(last.confidence * 100).round()} %).'
                : '${last.label ?? 'Anomalie'} détecté(e) (${(last.confidence * 100).round()} %). '
                    "Envoyé au service d'authenticité pour vérification.",
            color: AppColors.coral,
            icon: Icons.warning_amber_rounded,
          ),
        ] else if (_running && _error == null && _frames > 0) ...[
          const SizedBox(height: 10),
          const _Banner(
            text: 'Aucune anomalie détectée pour le moment.',
            color: AppColors.teal,
            icon: Icons.check_circle_outline_rounded,
          ),
        ],
        if (_alertsSent > 0) ...[
          const SizedBox(height: 6),
          Text('$_alertsSent alerte${_alertsSent > 1 ? 's' : ''} envoyée${_alertsSent > 1 ? 's' : ''} pendant cette session.',
              style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ],
        const SizedBox(height: 14),
        PrimaryButton(
          label: _running ? "Arrêter la détection" : 'Démarrer la détection',
          onPressed: _ctrl == null ? null : (_running ? _stop : _start),
        ),
        const SizedBox(height: 8),
        const Text(
          "Les images sont envoyées au serveur SafeCity pour analyse. Elles ne sont conservées que si un incident "
          "est détecté, et seul le personnel autorisé peut les voir. Gardez l'écran allumé pendant la détection.",
          style: TextStyle(fontSize: 10, height: 1.4, color: AppColors.muted),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.running});
  final bool running;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: (running ? AppColors.teal : Colors.black54),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(running ? Icons.radio_button_checked : Icons.pause_circle_outline,
              color: Colors.white, size: 14),
          const SizedBox(width: 6),
          Text(running ? 'Détection active' : 'En pause',
              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.color, required this.icon});
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 12, height: 1.4, fontWeight: FontWeight.w600, color: AppColors.ink)),
          ),
        ]),
      );
}
