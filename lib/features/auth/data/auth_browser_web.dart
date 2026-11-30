import 'dart:js_interop';
import '../domain/auth_links.dart';

@JS('window.history.replaceState')
external void _replaceState(JSAny? data, JSString title, JSString url);

void clearAuthBrowserUrl() {
  final clean = authWebBase(Uri.base).replace(fragment: '/auth/callback');
  _replaceState(null, ''.toJS, clean.toString().toJS);
}
