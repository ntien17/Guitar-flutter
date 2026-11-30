import 'dart:convert';
import 'dart:io';
import 'package:guitar_learning/core/config/supabase_config.dart';

/// Export only public Flutter configuration. Never pass an entire .env file
/// (which could later contain server credentials) to the Flutter compiler.
Map<String, String> flutterDevConfig(String source, {String? apiBaseUrl}) {
  const allowed = {
    'SUPABASE_URL',
    'SUPABASE_ANON_KEY',
    'SUPABASE_PUBLISHABLE_KEY',
    'API_BASE_URL'
  };
  final values = <String, String>{};
  for (final line
      in const LineSplitter().convert(source.replaceFirst('\uFEFF', ''))) {
    final match =
        RegExp(r'^\s*(?:export\s+)?([A-Z_]+)\s*=\s*(.*?)\s*$').firstMatch(line);
    if (match == null || !allowed.contains(match[1])) continue;
    var value = match[2]!;
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1);
    } else {
      value = value.replaceFirst(RegExp(r'\s+#.*$'), '').trim();
    }
    values[match[1]!] = value;
  }
  final config = SupabaseConfig(
      url: values['SUPABASE_URL'] ?? '',
      publishableKey: values['SUPABASE_PUBLISHABLE_KEY'] ?? '',
      anonKey: values['SUPABASE_ANON_KEY'] ?? '');
  if (config.validationError != null) {
    throw const FormatException(
        'Invalid public Supabase configuration in root .env.');
  }
  // An explicit device URL must override a desktop localhost in root .env.
  final api = apiBaseUrl ??
      (values['API_BASE_URL']?.isNotEmpty == true
          ? values['API_BASE_URL']!
          : 'http://localhost:3000');
  final uri = Uri.tryParse(api);
  if (uri == null ||
      !['http', 'https'].contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    throw const FormatException('API_BASE_URL must be an HTTP(S) origin.');
  }
  return {
    'SUPABASE_URL': config.url.trim(),
    if (config.publishableKey.isNotEmpty)
      'SUPABASE_PUBLISHABLE_KEY': config.publishableKey.trim()
    else
      'SUPABASE_ANON_KEY': config.anonKey.trim(),
    'API_BASE_URL': api,
  };
}

Future<void> main(List<String> args) async {
  final root = File.fromUri(Platform.script).parent.parent;
  final production = args.contains('--production');
  final environment = production ? 'production' : 'dev';
  try {
    final source = File('${root.path}/${production ? '.env.production.local' : '.env'}');
    if (!await source.exists()) {
      throw const FormatException('Missing root .env.');
    }
    final api = args.where((a) => a.startsWith('--api-base-url=')).firstOrNull;
    final values = flutterDevConfig(await source.readAsString(),
        apiBaseUrl: api?.substring('--api-base-url='.length));
    if (production) {
      for (final field in ['API_BASE_URL', 'SUPABASE_URL']) {
        final uri = Uri.parse(values[field]!);
        if (uri.scheme != 'https' || const {'localhost', '127.0.0.1', '::1', 'tegpwgotenoqisbwigqv.supabase.co'}.contains(uri.host)) {
          throw FormatException('Invalid Production origin for $field');
        }
      }
    }
    final output = File('${root.path}/.dart_tool/flutter_$environment.public.json');
    await output.parent.create(recursive: true);
    await output.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(values)}\n');
    stdout.writeln(
        'Flutter $environment public configuration ready.');
  } catch (_) {
    stderr.writeln(
        'Cannot prepare Flutter $environment: check the selected environment file for SUPABASE_URL, one public key and API_BASE_URL. Never use a secret/service_role key.');
    exitCode = 1;
  }
}
