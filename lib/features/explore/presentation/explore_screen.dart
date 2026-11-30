import 'package:flutter/material.dart';
import '../../learning/screens/lesson_list_screen.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});
  @override
  Widget build(BuildContext context) => const LessonListScreen(embedded: true);
}
