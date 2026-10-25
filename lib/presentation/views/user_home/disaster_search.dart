import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/data/service/weather/weather_service.dart';
import 'package:vanguard_mobile/domain/disaster/gdacs_cubit.dart';
import 'package:vanguard_mobile/domain/disaster/gdacs_state.dart';
import 'package:vanguard_mobile/presentation/views/incidents/gdacs_detail_page.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

class DisasterSearchPage extends StatefulWidget {
  final String initialQuery;

  const DisasterSearchPage({super.key, this.initialQuery = "fire"});

  @override
  State<DisasterSearchPage> createState() => _DisasterSearchPageState();
}

class _DisasterSearchPageState extends State<DisasterSearchPage> {
  late TextEditingController _controller;
  final ScrollController _scrollController = ScrollController();
  int _itemsToShow = 10;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);

    // Trigger a global alerts load so filterGlobal has data to work with.
    context.read<GdacsCubit>().loadGlobalAlerts();

    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 100) {
        setState(() {
          _itemsToShow += 10;
        });
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => context.pop(),
              ),
              Flexible(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'Search Disaster, Location, Status',
                    filled: true,
                    isDense: true,
                    fillColor: Colors.blue.shade100.withValues(alpha: 0.15),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: BorderSide.none,
                    ),
                    prefixIcon: const Icon(Icons.search, size: 20),
                  ),
                  onChanged: (_) {
                    setState(() => _itemsToShow = 10);
                  },
                ),
              ),
            ],
          ),
        ),
      ),

      body: BlocBuilder<GdacsCubit, GdacsState>(
        builder: (context, state) {
          if (state.isLoading && state.globalAlerts.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          final filtered = context.read<GdacsCubit>().filterGlobal(
            _controller.text,
          );

          if (filtered.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search_off, size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    'No disaster found',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Try adjusting your search',
                    style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                  ),
                ],
              ),
            );
          }

          final showList = _controller.text.isEmpty
              ? filtered.take(_itemsToShow).toList()
              : filtered;

          return RefreshIndicator(
            onRefresh: () => context.read<GdacsCubit>().loadGlobalAlerts(),
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: showList.length,
              itemBuilder: (context, index) {
                final alert = showList[index];

                return GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => GdacsDetailPage(event: alert),
                      ),
                    );
                  },
                  child: Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Hazard Icon
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: alert.badgeColor.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              alert.eventIcon,
                              color: alert.badgeColor,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Event details
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        alert.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (alert.isCurrent == true)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.red.withValues(
                                            alpha: 0.2,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: const Text(
                                          'ACTIVE',
                                          style: TextStyle(
                                            color: Colors.red,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),

                                // Alert Level Badge
                                if (alert.alertLevel != null)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: alert.alertColor.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${alert.alertLevel} Alert',
                                      style: TextStyle(
                                        color: alert.alertColor,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),

                                Text(
                                  alert.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.calendar_today,
                                      size: 13,
                                      color: Colors.grey,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${alert.date.myr}'.split(' ')[0],
                                      style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 11,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    if (alert.lat != 0 && alert.lon != 0) ...[
                                      const Icon(
                                        Icons.location_on,
                                        size: 13,
                                        color: Colors.grey,
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: FutureBuilder<String>(
                                          future: WeatherService().getCityName(
                                            alert.lat,
                                            alert.lon,
                                          ),
                                          builder: (ctx, snap) {
                                            if (snap.connectionState ==
                                                ConnectionState.waiting) {
                                              return const SizedBox(
                                                width: 10,
                                                height: 10,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 1,
                                                    ),
                                              );
                                            }
                                            if (snap.hasError ||
                                                !snap.hasData) {
                                              return Text(
                                                '${alert.lat.toStringAsFixed(2)}, ${alert.lon.toStringAsFixed(2)}',
                                                style: const TextStyle(
                                                  color: Colors.grey,
                                                  fontSize: 11,
                                                ),
                                              );
                                            }
                                            return Text(
                                              snap.data!,
                                              style: const TextStyle(
                                                color: Colors.grey,
                                                fontSize: 11,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),

                          // Arrow indicator
                          const Center(
                            child: Icon(
                              Icons.chevron_right,
                              color: Colors.grey,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
