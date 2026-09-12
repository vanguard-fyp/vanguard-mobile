import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';

class StatusCard extends StatelessWidget {
  final EqStatus status;

  const StatusCard({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final isNormal = status == EqStatus.normal;
    final locationAsync = context.watch<LocationCubit>().state;

    return Stack(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.secondary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              /// LEFT CONTENT
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Updated At: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year} ${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')} GST',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Everything looks normal.\nHave a great day!',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on,
                          size: 16,
                          color: Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            locationAsync.isLoading
                                ? 'Getting location...'
                                : locationAsync.data ?? 'Location unavailable',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            context.read<LocationCubit>().load();
                          },
                          child: const Text('Refresh'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              /// STATUS BADGE
              IntrinsicWidth(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isNormal
                        ? Theme.of(context).colorScheme.surfaceContainerHighest
                        : Colors.red.shade100,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isNormal
                            ? Icons.sentiment_satisfied_alt
                            : Icons.warning_amber_rounded,
                        size: 18,
                        color: isNormal
                            ? Theme.of(context).colorScheme.secondary
                            : Colors.red,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isNormal ? 'Normal' : 'Warning',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isNormal
                              ? Theme.of(context).colorScheme.secondary
                              : Colors.red,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        /// FAMILY IMAGE
        Positioned(
          bottom: 4,
          right: 4,
          child: Image.asset(
            'assets/images/family.png',
            height: 100,
            fit: BoxFit.contain,
          ),
        ),
      ],
    );
  }
}
