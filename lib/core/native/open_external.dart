import 'package:url_launcher/url_launcher.dart';

/// Opens an http(s) link in the browser / owning app. Other schemes are
/// ignored so API-supplied URLs can't launch arbitrary intents.
Future<void> openExternal(String? url) async {
  final uri = url == null ? null : Uri.tryParse(url);
  if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// Opens an http(s) link in the in-app browser sheet (SFSafariViewController /
/// Chrome Custom Tabs) so the user stays inside Nexus.
Future<void> openInAppBrowser(String? url) async {
  final uri = url == null ? null : Uri.tryParse(url);
  if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
    await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
  }
}
