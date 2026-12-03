import 'package:url_launcher/url_launcher.dart';

/// Ajoute https:// si l'utilisateur a saisi un domaine nu.
String normalizeHttpUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';
  if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(value)) {
    return 'https://$value';
  }
  return value;
}

/// Vrai si la saisie ressemble à une adresse web valide.
bool isLikelyWebUrl(String raw) {
  final uri = Uri.tryParse(normalizeHttpUrl(raw));
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.contains('.');
}

/// Ouvre le lien dans le navigateur du téléphone.
Future<bool> openExternalLink(String raw) async {
  final uri = Uri.tryParse(normalizeHttpUrl(raw));
  if (uri == null || !uri.hasAuthority) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
