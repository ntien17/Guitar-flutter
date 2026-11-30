import 'package:flutter/material.dart';
import '../../core/theme/design_tokens.dart';

class PageContent extends StatelessWidget {
  const PageContent({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: DesignLayout.content),
          child: Padding(
            padding: EdgeInsets.all(
                MediaQuery.sizeOf(context).width < DesignLayout.compact
                    ? DesignSpace.lg
                    : DesignSpace.xl),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children),
          ),
        ),
      ),
    );
  }
}
