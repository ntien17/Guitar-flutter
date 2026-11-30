import 'package:flutter/material.dart';

class HomeProgressCard extends StatelessWidget {
  const HomeProgressCard(
      {super.key,
      required this.completed,
      required this.total,
      required this.minutes});
  final int completed, total, minutes;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Hành trình của bạn',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Text('$completed/$total bài · $minutes phút luyện tập'),
            const SizedBox(height: 16),
            LinearProgressIndicator(
                value: total == 0 ? 0 : (completed / total).clamp(0, 1))
          ])));
}
