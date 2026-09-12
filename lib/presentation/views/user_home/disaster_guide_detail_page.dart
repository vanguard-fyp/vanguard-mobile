import 'package:flutter/material.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';

class DisasterGuideDetailPage extends StatelessWidget {
  final IconData icon;
  final String label;
  final int index;

  const DisasterGuideDetailPage({
    super.key,
    required this.icon,
    required this.label,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final tips = [
      'Move to higher ground immediately and avoid all flooded areas and roads.',
      'Drop, cover, and hold on. Stay indoors until shaking stops completely.',
      'Evacuate immediately to higher ground. Follow all tsunami alerts and warnings.',
      'Stay low to avoid smoke inhalation. Exit the building quickly but safely.',
      'Follow local evacuation routes and stay away from all lava zones and ash fall areas.',
      'Secure all loose objects and avoid outdoor activities until winds subside.',
    ];

    final severity = ['Alert', 'Danger', 'Danger', 'Alert', 'Alert', 'Alert'];

    final dosList = [
      [
        'Move to higher ground',
        'Turn off utilities if safe',
        'Prepare emergency kit',
        'Monitor weather updates',
      ],
      [
        'Drop under sturdy furniture',
        'Stay away from windows',
        'Keep emergency supplies ready',
        'Identify safe spots in advance',
      ],
      [
        'Evacuate to high ground',
        'Follow evacuation routes',
        'Listen to emergency broadcasts',
        'Move inland immediately',
      ],
      [
        'Crawl low under smoke',
        'Test doors before opening',
        'Use stairs only',
        'Close doors behind you',
      ],
      [
        'Evacuate if instructed',
        'Wear protective masks',
        'Stay indoors during ashfall',
        'Follow official guidance',
      ],
      [
        'Stay indoors',
        'Close windows and doors',
        'Avoid windows',
        'Secure outdoor items',
      ],
    ];

    final dontsList = [
      [
        'Don\'t drive through water',
        'Don\'t touch electrical equipment',
        'Don\'t return home too early',
        'Don\'t ignore warnings',
      ],
      [
        'Don\'t use elevators',
        'Don\'t rush outside',
        'Don\'t stand near windows',
        'Don\'t light matches if gas smell',
      ],
      [
        'Don\'t wait for visible waves',
        'Don\'t return before all-clear',
        'Don\'t go to beach',
        'Don\'t ignore warning signs',
      ],
      [
        'Don\'t use elevators',
        'Don\'t open hot doors',
        'Don\'t go back inside',
        'Don\'t inhale smoke',
      ],
      [
        'Don\'t approach lava flows',
        'Don\'t ignore evacuation orders',
        'Don\'t breathe volcanic ash',
        'Don\'t drive through ashfall',
      ],
      [
        'Don\'t go outside',
        'Don\'t stand near windows',
        'Don\'t use umbrellas',
        'Don\'t park under trees',
      ],
    ];

    final supplies = [
      [
        'Water (3-day supply)',
        'Non-perishable food',
        'Waterproof bags',
        'Life jackets',
        'Battery radio',
      ],
      [
        'First aid kit',
        'Flashlight & batteries',
        'Whistle',
        'Sturdy shoes',
        'Water bottles',
      ],
      [
        'Emergency backpack',
        'Important documents',
        'Phone charger',
        'Whistle',
        'First aid kit',
      ],
      [
        'Fire extinguisher',
        'Escape ladder',
        'Smoke masks',
        'Flashlight',
        'Blanket',
      ],
      [
        'Dust masks/N95',
        'Goggles',
        'Emergency supplies',
        'Battery radio',
        'Sealed food/water',
      ],
      [
        'Flashlight',
        'Battery radio',
        'First aid kit',
        'Water supply',
        'Non-perishable food',
      ],
    ];

    final evacuationCenters = [
      'Community Hall A, Downtown',
      'School Gym B, Central District',
      'Sports Complex C, Seaside',
      'City Fire Station D, Main Street',
      'Town Hall E, North Side',
      'Community Center F, West End',
    ];

    final emergencyContacts = [
      [
        {'name': 'Police', 'number': '110'},
        {'name': 'Ambulance', 'number': '118'},
        {'name': 'Fire Dept', 'number': '113'},
      ],
      [
        {'name': 'Police', 'number': '110'},
        {'name': 'Ambulance', 'number': '118'},
        {'name': 'Fire Dept', 'number': '113'},
      ],
      [
        {'name': 'Police', 'number': '110'},
        {'name': 'Ambulance', 'number': '118'},
        {'name': 'Coast Guard', 'number': '118'},
      ],
      [
        {'name': 'Fire Dept', 'number': '113'},
        {'name': 'Police', 'number': '110'},
        {'name': 'Ambulance', 'number': '118'},
      ],
      [
        {'name': 'Police', 'number': '110'},
        {'name': 'Disaster Mgmt', 'number': '113'},
        {'name': 'Ambulance', 'number': '118'},
      ],
      [
        {'name': 'Police', 'number': '110'},
        {'name': 'Weather Service', 'number': '113'},
        {'name': 'Ambulance', 'number': '118'},
      ],
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.backgroundDark : AppColors.primary,
        foregroundColor: AppColors.textDark,
        elevation: 0,
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20.0),
        children: [
          // Header Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? AppColors.primary.withValues(alpha: 0.3)
                    : AppColors.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    size: 40,
                    color: isDark
                        ? AppColors.backgroundLight
                        : AppColors.primary,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppColors.textDark
                              : AppColors.textLight,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: severity[index] == 'Danger'
                              ? (isDark ? AppColors.offWhite : AppColors.navy)
                              : AppColors.steelBlue,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          severity[index].toUpperCase(),
                          style: TextStyle(
                            color: isDark && severity[index] == 'Danger'
                                ? Colors.black
                                : Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Quick Tip
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: AppColors.primary, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tips[index],
                    style: TextStyle(
                      fontSize: 15,
                      color: isDark ? AppColors.textDark : AppColors.textLight,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // DO's Section
          _buildSectionTitle(
            'DO\'s',
            isDark ? AppColors.offWhite : AppColors.navy,
          ),
          const SizedBox(height: 12),
          ...dosList[index].map((item) => _buildChecklistItem(item, true)),
          const SizedBox(height: 24),

          // DON'Ts Section
          _buildSectionTitle('DON\'Ts', Colors.redAccent.shade200),
          const SizedBox(height: 12),
          ...dontsList[index].map((item) => _buildChecklistItem(item, false)),
          const SizedBox(height: 24),

          // Essential Supplies
          _buildSectionTitle('Essential Supplies', AppColors.softBlue),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? AppColors.primary.withValues(alpha: 0.3)
                    : AppColors.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: supplies[index].map((supply) {
                return Chip(
                  label: Text(
                    supply,
                    style: TextStyle(
                      color: isDark ? AppColors.textDark : AppColors.textLight,
                      fontSize: 13,
                    ),
                  ),
                  backgroundColor: isDark
                      ? AppColors.primary.withValues(alpha: 0.2)
                      : AppColors.primary.withValues(alpha: 0.1),
                  side: BorderSide(
                    color: isDark
                        ? AppColors.primary.withValues(alpha: 0.4)
                        : AppColors.primary.withValues(alpha: 0.3),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 24),

          // Evacuation Center
          _buildSectionTitle('Nearest Evacuation Center', AppColors.secondary),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.location_on, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    evacuationCenters[index],
                    style: TextStyle(
                      fontSize: 15,
                      color: isDark ? AppColors.textDark : AppColors.textLight,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios,
                  size: 16,
                  color: AppColors.primary,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Emergency Contacts
          _buildSectionTitle('Emergency Contacts', AppColors.secondary),
          const SizedBox(height: 12),
          ...emergencyContacts[index].map((contact) {
            IconData contactIcon;
            Color iconColor;

            switch (contact['name']) {
              case 'Police':
                contactIcon = Icons.local_police;
                iconColor = AppColors.steelBlue;
                break;
              case 'Ambulance':
                contactIcon = Icons.local_hospital;
                iconColor = AppColors.secondary;
                break;
              case 'Fire Dept':
                contactIcon = Icons.fire_extinguisher;
                iconColor = AppColors.primary;
                break;
              case 'Coast Guard':
                contactIcon = Icons.sailing;
                iconColor = AppColors.softBlue;
                break;
              case 'Disaster Mgmt':
                contactIcon = Icons.emergency;
                iconColor = AppColors.steelBlue;
                break;
              case 'Weather Service':
                contactIcon = Icons.cloud;
                iconColor = AppColors.primary;
                break;
              default:
                contactIcon = Icons.phone;
                iconColor = AppColors.primary;
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? AppColors.primary.withValues(alpha: 0.3)
                      : AppColors.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(contactIcon, color: iconColor, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      contact['name']!,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? AppColors.textDark
                            : AppColors.textLight,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      contact['number']!,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: iconColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.phone, color: iconColor),
                ],
              ),
            );
          }),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, Color color) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildChecklistItem(String text, bool isDo) {
    return Builder(
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDo
                ? isDark
                      ? AppColors.steelBlue.withValues(alpha: 0.2)
                      : AppColors.steelBlue.withValues(alpha: 0.1)
                : isDark
                ? AppColors.navy.withValues(alpha: 0.3)
                : AppColors.navy.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDo
                  ? isDark
                        ? AppColors.steelBlue.withValues(alpha: 0.4)
                        : AppColors.steelBlue.withValues(alpha: 0.3)
                  : isDark
                  ? AppColors.navy.withValues(alpha: 0.5)
                  : AppColors.navy.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isDo ? Icons.check_circle : Icons.cancel,
                size: 20,
                color: isDo ? AppColors.steelBlue : AppColors.navy,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? AppColors.textDark : AppColors.textLight,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
