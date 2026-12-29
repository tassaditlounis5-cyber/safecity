import 'package:shared_preferences/shared_preferences.dart';

/// Adresse du serveur (backend FastAPI).
///
/// - Émulateur Android : http://10.0.2.2:8000 (le « localhost » du PC vu depuis l'émulateur)
/// - Vrai téléphone    : http://IP_DU_PC:8000 (même Wi-Fi), modifiable depuis l'écran de connexion
/// Valeur par défaut au lancement : flutter run --dart-define=API_URL=http://192.168.1.10:8000
class ApiConfig {
  static const String defaultUrl =
      String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000');
  static const _key = 'api_url';

  static String baseUrl = defaultUrl;

  static String normalize(String raw) {
    var v = raw.trim();
    if (v.isEmpty) return defaultUrl;
    if (!v.startsWith('http://') && !v.startsWith('https://')) v = 'http://$v';
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      if (saved != null && saved.isNotEmpty) baseUrl = saved;
    } catch (_) {
      // stockage indisponible : on garde l'adresse par défaut
    }
  }

  static Future<void> save(String raw) async {
    baseUrl = normalize(raw);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, baseUrl);
    } catch (_) {}
  }
}
