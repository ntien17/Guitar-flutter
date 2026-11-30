import 'package:flutter/material.dart';
import '../widgets/auth_form_screen.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, this.next});
  final String? next;
  @override
  Widget build(BuildContext context) =>
      AuthFormScreen(mode: AuthFormMode.login, next: next);
}
