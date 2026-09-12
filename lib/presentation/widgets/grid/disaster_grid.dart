import 'package:flutter/material.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_detail_page.dart';

class DisasterGrid extends StatelessWidget {
  const DisasterGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final items = [
      Icons.water,
      Icons.public,
      Icons.waves,
      Icons.local_fire_department,
      Icons.terrain,
      Icons.air,
    ];

    final labels = [
      'Floods',
      'Earthquake',
      'Tsunami',
      'Fire',
      'Volcano',
      'Strong Winds',
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.95,
      ),
      itemBuilder: (context, index) {
        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => DisasterGuideDetailPage(
                  icon: items[index],
                  label: labels[index],
                  index: index,
                ),
              ),
            );
          },
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.softBlue.withValues(alpha: 0.2),
                  AppColors.primary.withValues(alpha: 0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(items[index], size: 36, color: AppColors.primary),
                const SizedBox(height: 8),
                Text(
                  labels[index],
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
