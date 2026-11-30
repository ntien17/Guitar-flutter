import 'package:flutter/material.dart';
import '../widgets/auth_form_screen.dart';

class ResetPasswordScreen extends StatelessWidget {
  const ResetPasswordScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const AuthFormScreen(mode: AuthFormMode.reset);
}
