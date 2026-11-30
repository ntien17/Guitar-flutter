import 'package:flutter/material.dart';
import '../widgets/auth_form_screen.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key, this.next});
  final String? next;
  @override
  Widget build(BuildContext context) =>
      AuthFormScreen(mode: AuthFormMode.register, next: next);
}
