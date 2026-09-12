import 'package:flutter/material.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/custom_card.dart';

class ImageCard extends StatelessWidget {
  final String imagePath;
  final bool isAsset;
  final String title;
  final String subtitle;
  final double height;
  final double width;

  const ImageCard({
    super.key,
    required this.imagePath,
    required this.title,
    required this.subtitle,
    this.isAsset = false,
    this.height = 300,
    this.width = double.infinity,
  });

  @override
  Widget build(BuildContext context) {
    final TextStyle titleStyle =
        Theme.of(context).textTheme.titleMedium!.copyWith(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            );

    final TextStyle subtitleStyle =
        Theme.of(context).textTheme.bodySmall!.copyWith(
              color: Theme.of(context).colorScheme.onSecondary,
            );

    return CustomCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: width,
              height: height,
              child: isAsset
                  ? Image.asset(imagePath, fit: BoxFit.cover)
                  : Image.network(imagePath, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 12),
          Text(title, style: titleStyle),
          const SizedBox(height: 4),
          Row(
            children: [
              const SizedBox(
                width: 3,
              ),
              Text(subtitle, style: subtitleStyle),
            ],
          ),
        ],
      ),
    );
  }
}
