import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

String _argument(List<String> arguments, String name) {
  final prefix = '--$name=';
  final value = arguments
      .where((argument) => argument.startsWith(prefix))
      .map((argument) => argument.substring(prefix.length))
      .firstOrNull;
  if (value == null || value.trim().isEmpty) {
    throw ArgumentError('Missing required argument --$name');
  }
  return value.trim();
}

bool _flag(List<String> arguments, String name) =>
    arguments.contains('--$name');

bool _isLoopbackHost(String host) {
  final normalized = host.toLowerCase();
  if (normalized == 'localhost' || normalized.endsWith('.localhost')) {
    return true;
  }
  return InternetAddress.tryParse(normalized)?.isLoopback ?? false;
}

Uri validateApiBaseUrl(String value, {bool production = false}) {
  final uri = Uri.parse(value.trim());
  if (!uri.hasScheme || uri.host.isEmpty) {
    throw ArgumentError.value(uri, 'api-base-url', 'Must be an absolute URL');
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw ArgumentError.value(
      uri,
      'api-base-url',
      'Only HTTP and HTTPS URLs are supported',
    );
  }
  if (production && uri.scheme != 'https') {
    throw ArgumentError.value(
      uri,
      'api-base-url',
      'Production API URLs must use HTTPS',
    );
  }
  if (production && _isLoopbackHost(uri.host)) {
    throw ArgumentError.value(
      uri,
      'api-base-url',
      'Production API URLs must not target a loopback host',
    );
  }
  return uri;
}

String _origin(Uri uri) {
  return uri.replace(path: '', query: null, fragment: null).toString();
}

void main(List<String> arguments) {
  final apiUri = validateApiBaseUrl(
    _argument(arguments, 'api-base-url'),
    production: _flag(arguments, 'production'),
  );
  final templatePath = _argument(arguments, 'template');
  final outputPath = _argument(arguments, 'output');
  final apiOrigin = _origin(apiUri);
  final wsOrigin = apiUri
      .replace(
        scheme: apiUri.scheme == 'https' ? 'wss' : 'ws',
        path: '',
        query: null,
        fragment: null,
      )
      .toString();

  var rendered = File(templatePath)
      .readAsStringSync()
      .replaceAll('{{FIESTAAA_API_ORIGIN}}', apiOrigin)
      .replaceAll('{{FIESTAAA_WS_ORIGIN}}', wsOrigin);
  if (rendered.contains('{{GUEST_SCRIPT}}')) {
    if (apiUri.userInfo.isNotEmpty || apiUri.hasQuery || apiUri.hasFragment) {
      throw ArgumentError('The guest API URL must be a public base URL');
    }
    final api = apiUri.toString().replaceFirst(RegExp(r'/+$'), '');
    final script = File('tool/guest/guest.js').readAsStringSync();
    final style = File('tool/guest/guest.css').readAsStringSync();
    final page = File('tool/guest/page.html')
        .readAsStringSync()
        .replaceFirst('{{API}}', const HtmlEscape().convert(api))
        .replaceFirst('{{SCRIPT}}', script)
        .replaceFirst('{{STYLE}}', style);
    final target =
        arguments.any((argument) => argument.startsWith('--guest-output='))
        ? File(_argument(arguments, 'guest-output'))
        : File.fromUri(File(outputPath).absolute.uri.resolve('guest.html'));
    target.parent.createSync(recursive: true);
    target.writeAsStringSync(page);
    String digest(String text) =>
        base64.encode(sha256.convert(utf8.encode(text)).bytes);
    rendered = rendered
        .replaceAll('{{GUEST_SCRIPT}}', digest(script))
        .replaceAll('{{GUEST_STYLE}}', digest(style));
  }
  if (rendered.contains('{{FIESTAAA_')) {
    throw StateError('The nginx template still contains unresolved values');
  }

  final output = File(outputPath);
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(rendered);
}
