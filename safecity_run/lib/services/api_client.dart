import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config.dart';

/// Erreur renvoyée par l'API (ou réseau injoignable), avec un message lisible en français.
class ApiException implements Exception {
  ApiException(this.message, {this.status});
  final String message;
  final int? status;

  bool get isNetwork => status == null;

  @override
  String toString() => message;
}

/// Client HTTP de l'application : ajoute le jeton de connexion et traduit les erreurs.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  String? token;

  /// Appelé quand le serveur répond 401 alors qu'on était connecté (session expirée).
  void Function()? onUnauthorized;

  static const _timeout = Duration(seconds: 12);

  Uri _uri(String path, [Map<String, String>? query]) {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    return (query == null || query.isEmpty) ? uri : uri.replace(queryParameters: query);
  }

  Map<String, String> get authHeaders =>
      token == null ? <String, String>{} : {'Authorization': 'Bearer $token'};

  /// Adresse complète d'une ressource du serveur (ex. photo d'une alerte).
  String absolute(String path) => '${ApiConfig.baseUrl}$path';

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send(() => http.get(_uri(path, query), headers: authHeaders));

  Future<dynamic> post(String path, {Object? body}) => _send(() => http.post(
        _uri(path),
        headers: {...authHeaders, 'Content-Type': 'application/json'},
        body: jsonEncode(body ?? <String, dynamic>{}),
      ));

  Future<dynamic> patch(String path, {Object? body}) => _send(() => http.patch(
        _uri(path),
        headers: {...authHeaders, 'Content-Type': 'application/json'},
        body: jsonEncode(body ?? <String, dynamic>{}),
      ));

  Future<dynamic> delete(String path) =>
      _send(() => http.delete(_uri(path), headers: authHeaders));

  /// Envoi d'un formulaire avec une photo optionnelle (signalement d'une alerte).
  Future<dynamic> postMultipart(
    String path, {
    required Map<String, String> fields,
    String? filePath,
    String fileField = 'photo',
  }) =>
      _send(() async {
        final req = http.MultipartRequest('POST', _uri(path));
        req.headers.addAll(authHeaders);
        req.fields.addAll(fields);
        if (filePath != null) {
          req.files.add(await http.MultipartFile.fromPath(fileField, filePath));
        }
        final streamed = await req.send();
        return http.Response.fromStream(streamed);
      });

  Future<dynamic> _send(Future<http.Response> Function() call) async {
    final http.Response r;
    try {
      r = await call().timeout(_timeout);
    } on TimeoutException {
      throw ApiException(_unreachable());
    } catch (_) {
      throw ApiException(_unreachable());
    }
    return _handle(r);
  }

  String _unreachable() =>
      'Serveur injoignable (${ApiConfig.baseUrl}). Vérifiez que le backend est lancé et que '
      "l'adresse du serveur est correcte (même Wi-Fi pour un téléphone).";

  dynamic _handle(http.Response r) {
    dynamic body;
    if (r.bodyBytes.isNotEmpty) {
      try {
        body = jsonDecode(utf8.decode(r.bodyBytes));
      } catch (_) {
        body = null;
      }
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return body;

    var message = 'Erreur du serveur (${r.statusCode}).';
    if (body is Map && body['detail'] != null) {
      final d = body['detail'];
      if (d is String) {
        message = d;
      } else if (d is List && d.isNotEmpty) {
        final first = d.first;
        message = first is Map && first['msg'] != null ? '${first['msg']}' : '$first';
      }
    }
    if (r.statusCode == 401 && token != null) {
      token = null;
      onUnauthorized?.call();
      message = 'Session expirée. Reconnectez-vous.';
    }
    throw ApiException(message, status: r.statusCode);
  }
}
