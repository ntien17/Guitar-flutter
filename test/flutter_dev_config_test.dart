import 'package:flutter_test/flutter_test.dart';
import '../tool/flutter_dev_config.dart';

void main() {
  test('explicit Android URL overrides desktop dotenv URL', () {
    final result = flutterDevConfig('''
SUPABASE_URL=https://example.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_test_only
API_BASE_URL=http://localhost:3000
''', apiBaseUrl: 'http://10.0.2.2:3000');
    expect(result['API_BASE_URL'], 'http://10.0.2.2:3000');
  });
  test('Flutter development export includes only public allowlisted values',
      () {
    final result = flutterDevConfig('''
SUPABASE_URL=https://example.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_test_only
SUPABASE_ADMIN_KEY=sb_secret_never_export
PASSWORD=private
API_BASE_URL=http://localhost:3000
''');
    expect(result.keys.toSet(),
        {'SUPABASE_URL', 'SUPABASE_PUBLISHABLE_KEY', 'API_BASE_URL'});
    expect(result.toString(), isNot(contains('sb_secret_never_export')));
    expect(result.toString(), isNot(contains('private')));
  });
  test('quoted dotenv values and missing API URL use development defaults', () {
    final result = flutterDevConfig('''
# local configuration
export SUPABASE_URL="https://example.supabase.co"
SUPABASE_PUBLISHABLE_KEY='sb_publishable_test_only'
''', apiBaseUrl: 'http://10.0.2.2:3000');
    expect(result['API_BASE_URL'], 'http://10.0.2.2:3000');
    expect(result['SUPABASE_URL'], 'https://example.supabase.co');
  });
  test('missing public config and privileged keys are rejected', () {
    expect(() => flutterDevConfig(''), throwsFormatException);
    expect(
        () => flutterDevConfig(
            'SUPABASE_URL=https://example.supabase.co\nSUPABASE_ANON_KEY=sb_secret_forbidden'),
        throwsFormatException);
  });
}
