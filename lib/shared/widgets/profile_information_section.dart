import 'package:flutter/material.dart';

class ProfileInformationItem {
  const ProfileInformationItem({required this.label, required this.value});

  final String label;
  final String value;
}

class ProfileInformationSection extends StatelessWidget {
  const ProfileInformationSection({
    required this.title,
    required this.items,
    this.description,
    super.key,
  });

  final String title;
  final List<ProfileInformationItem> items;
  final String? description;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (var index = 0; index < items.length; index++) ...[
                if (index > 0) const Divider(height: 1),
                ListTile(
                  dense: true,
                  title: Text(items[index].label),
                  subtitle: Text(
                    items[index].value.trim().isEmpty
                        ? 'No registrado'
                        : items[index].value,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: 12),
          Text(description!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
  }
}
