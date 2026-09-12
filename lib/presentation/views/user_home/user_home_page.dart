import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';

import 'package:vanguard_mobile/data/model/weather.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';
import 'package:vanguard_mobile/domain/weather/weather_cubit.dart';
import 'package:vanguard_mobile/presentation/layout/user_home/panic_overlay.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/status_card.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/warning_card.dart';
import 'package:vanguard_mobile/presentation/widgets/grid/disaster_grid.dart';
import 'package:vanguard_mobile/presentation/widgets/tiles/weather_tile.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final status = context.select<HomeCubit, EqStatus>((cubit) => cubit.state.eqStatus);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset(
              'assets/logo/zowe_logo.png',
              fit: BoxFit.cover,
              height: 45,
            ),
            const SizedBox(width: 8),
            Text(
              'Vanguard',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                fontFamily: GoogleFonts.dancingScript().fontFamily,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              context.push('/search-disaster?query=');
            },
            tooltip: "Search Disaster, Location, Status",
          ),
        ],

        // backgroundColor: Colors.transparent,
        // elevation: 0,
        // scrolledUnderElevation: 0,
      ),
      body: Stack(
        children: [
          /// =======================
          /// MAIN UI
          /// =======================
          RefreshIndicator(
            onRefresh: () async {
              await context.read<LocationCubit>().load();
            },
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                16 + kToolbarHeight + MediaQuery.of(context).padding.top,
                16,
                16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusCard(status: status),
                  const SizedBox(height: 16),
                  const WarningCard(),
                  const SizedBox(height: 15),
                  // TextField(
                  //   onTap: () {
                  //     context.push('/search-disaster?query=');
                  //   },
                  //   decoration: InputDecoration(
                  //     hintText: 'Search Disaster, Location, Status',
                  //     prefixIcon: const Icon(Icons.search),
                  //     filled: true,
                  //     fillColor: Colors.blue.shade100.withValues(alpha: 0.15),
                  //     border: OutlineInputBorder(
                  //       borderRadius: BorderRadius.circular(30),
                  //       borderSide: BorderSide.none,
                  //     ),
                  //   ),
                  // ),
                  // const SizedBox(height: 20),
                  Text(
                    'Disaster Guide',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const DisasterGrid(),
                  const SizedBox(height: 20),
                  Text(
                    'Weather Forecast',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  BlocBuilder<WeatherCubit, AsyncState<List<WeatherInfo>>>(
                    builder: (context, weatherAsync) {
                      final weatherList = weatherAsync.data;
                      if (weatherAsync.isLoading) {
                        return Column(
                          children: [
                            const SizedBox(height: 10),
                            Center(
                              child: Lottie.asset(
                                'assets/lottie/loading.json',
                                width: 100,
                                height: 100,
                              ),
                            ),
                          ],
                        );
                      }
                      if (weatherList == null || weatherList.isEmpty) {
                        return const Text('Weather unavailable');
                      }
                      return SizedBox(
                        height: 140,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: weatherList.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, index) =>
                              WeatherTile(weather: weatherList[index]),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          /// =======================
          /// PANIC MODE OVERLAY
          /// =======================
          context.select<HomeCubit, bool>((cubit) => cubit.state.panicMode)
              ? const PanicOverlay()
              : const SizedBox(),
        ],
      ),
    );
  }
}
