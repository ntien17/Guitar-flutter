import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/core/config/supabase_config.dart';
import 'package:guitar_learning/core/router/app_router.dart';
import 'package:guitar_learning/core/services/supabase_bootstrap.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Deliberately non-working test fixtures, never real project credentials.
const publicConfig = SupabaseConfig(
  url: 'https://unit-test.invalid',
  publishableKey: 'sb_publishable_unit_test_fixture',
);

String jwtFixture(String role) {
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode({
        'role': role
      })}.fixture';
}

void main() {
  group('Supabase public configuration', () {
    test('Missing and incomplete configuration is explicit', () {
      for (final config in [
        const SupabaseConfig(url: ''),
        const SupabaseConfig(url: 'https://unit-test.invalid'),
        const SupabaseConfig(url: '', publishableKey: 'sb_publishable_fixture'),
      ]) {
        expect(config.isMissing, isTrue);
        expect(config.validationError, isNotNull);
      }
    });

    test('Accepts publishable key and legacy anon JWT', () {
      expect(publicConfig.validationError, isNull);
      final config =
          SupabaseConfig(url: publicConfig.url, anonKey: jwtFixture('anon'));
      expect(config.validationError, isNull);
      expect(config.clientKey, jwtFixture('anon'));
    });

    test('Rejects privileged keys, malformed tokens and ambiguous definitions',
        () {
      for (final key in [
        'sb_secret_test_fixture',
        jwtFixture('service_role'),
        jwtFixture('authenticated'),
        'not-a-key',
        'x.!.x',
        'x.e30.x',
        'sb_publishable_',
      ]) {
        final error = SupabaseConfig(url: publicConfig.url, publishableKey: key)
            .validationError;
        expect(error, isNotNull);
        expect(error, isNot(contains(key)));
      }
      expect(
          const SupabaseConfig(
                  url: 'https://unit-test.invalid',
                  publishableKey: 'sb_publishable_one',
                  anonKey: 'sb_publishable_two')
              .validationError,
          isNotNull);
    });

    test('HTTPS is required except for local development origins', () {
      for (final url in [
        'not a url',
        'http://remote.invalid',
        'ftp://remote.invalid',
        'https://user:password@remote.invalid',
        'https://remote.invalid?secret=value',
        'https://remote.invalid/#fragment',
        'https://remote.invalid/path',
      ]) {
        expect(
            SupabaseConfig(url: url, publishableKey: publicConfig.clientKey)
                .validationError,
            isNotNull);
      }
      for (final url in [
        'https://unit-test.invalid/',
        'http://localhost:54321',
        'http://127.0.0.1:54321',
        'http://[::1]:54321',
      ]) {
        expect(
            SupabaseConfig(url: url, publishableKey: publicConfig.clientKey)
                .validationError,
            isNull);
      }
    });
  });

  test('Invalid or missing configuration never invokes the SDK', () async {
    var calls = 0;
    for (final config in [
      const SupabaseConfig(url: ''),
      const SupabaseConfig(
          url: 'https://unit-test.invalid',
          publishableKey: 'sb_secret_fixture'),
    ]) {
      final result = await const SupabaseBootstrap().initialize(config,
          initializer: (_) async {
        calls++;
        throw StateError('Must not initialize');
      });
      expect(result.client, isNull);
      expect(
          result.status,
          config.isMissing
              ? SupabaseStartupStatus.missingConfiguration
              : SupabaseStartupStatus.invalidConfiguration);
    }
    expect(calls, 0);
  });

  test('Initialization failure is sanitized and never fabricates a client',
      () async {
    final result = await const SupabaseBootstrap().initialize(publicConfig,
        initializer: (_) async =>
            throw StateError('private-token-in-sdk-error'));
    expect(result.status, SupabaseStartupStatus.initializationFailed);
    expect(result.client, isNull);
    expect(result.message, isNot(contains('private-token-in-sdk-error')));
  });

  test(
      'Successful initialization exposes the supplied SDK client through a provider',
      () async {
    // Constructor only: no requests, auth or Supabase.instance initialization.
    final client = SupabaseClient(publicConfig.url, publicConfig.clientKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false));
    addTearDown(client.dispose);
    var calls = 0;
    final result = await const SupabaseBootstrap().initialize(publicConfig,
        initializer: (config) async {
      calls++;
      expect(config, same(publicConfig));
      return client;
    });
    final container = ProviderContainer(overrides: [
      supabaseStartupProvider.overrideWithValue(result),
    ]);
    addTearDown(container.dispose);
    expect(result.status, SupabaseStartupStatus.initialized);
    expect(container.read(supabaseClientProvider), same(client));
    expect(calls, 1);
  });

  test('Backend state changes do not recreate the router', () {
    final container = ProviderContainer(overrides: [
      supabaseStartupProvider.overrideWithValue(
          const SupabaseStartupResult.unavailable(
              SupabaseStartupStatus.missingConfiguration, 'Chưa cấu hình.')),
    ]);
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);
    container.updateOverrides([
      supabaseStartupProvider.overrideWithValue(
          const SupabaseStartupResult.unavailable(
              SupabaseStartupStatus.initializationFailed,
              'Khởi tạo thất bại.')),
    ]);
    expect(container.read(appRouterProvider), same(router));
    expect(container.read(supabaseClientProvider), isNull);
  });
}
