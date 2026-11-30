import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/feature_catalog.dart';

class FeatureGrid extends StatelessWidget {
  const FeatureGrid({super.key, this.limit});
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final features =
        featureDestinations.take(limit ?? featureDestinations.length);
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 650
          ? 3
          : constraints.maxWidth < 300
              ? 1
              : 2;
      final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final feature in features)
            SizedBox(
              width: width,
              child: Card(
                child: InkWell(
                  onTap: () => context.push(feature.path),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(feature.icon,
                              color: Theme.of(context).colorScheme.primary,
                              size: 28),
                          const SizedBox(height: 16),
                          Text(feature.title,
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 6),
                          Text(feature.description),
                          const SizedBox(height: 12),
                          const Text('Bắt đầu  →'),
                        ]),
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}
