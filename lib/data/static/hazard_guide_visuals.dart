import 'package:flutter/material.dart';

/// Display-only shorthand for guide items: an icon and a 2–4 word label for
/// the Safety tips tiles.
///
/// The full sentences in `hazard_guide_data.dart` stay the source of truth:
/// the offline AI builds its knowledge from them, and the tiles show them in
/// full on tap. This map only changes what fits on a tile, keyed by the exact
/// sentence, so editing a sentence there just falls back to [visualFor]'s
/// default until a matching entry is added here.
class GuideVisual {
  const GuideVisual(this.icon, this.short);

  final IconData icon;
  final String short;
}

GuideVisual visualFor(String item) =>
    kGuideVisuals[item] ?? GuideVisual(Icons.circle_outlined, _shorten(item));

String _shorten(String s) {
  final words = s.replaceFirst(RegExp(r"^Don't\s+"), '').split(' ');
  return words.take(3).join(' ');
}

const Map<String, GuideVisual> kGuideVisuals = {
  // ── Flood ──────────────────────────────────────────────────────────────
  'Move to higher ground before water rises': GuideVisual(
    Icons.terrain_rounded,
    'Higher ground',
  ),
  'Turn off the main water, gas, and electricity supply': GuideVisual(
    Icons.power_off_rounded,
    'Utilities off',
  ),
  'Keep important documents in a waterproof bag': GuideVisual(
    Icons.folder_rounded,
    'Docs waterproof',
  ),
  'Monitor Radio Malaysia / Bernama for the latest updates': GuideVisual(
    Icons.radio_rounded,
    'Follow the news',
  ),
  'Follow instructions from authorities and local enforcement': GuideVisual(
    Icons.local_police_rounded,
    'Obey authorities',
  ),
  'Help elderly or disabled neighbours to evacuate': GuideVisual(
    Icons.elderly_rounded,
    'Help neighbours',
  ),
  "Don't drive through flooded roads": GuideVisual(
    Icons.directions_car_rounded,
    'Flooded roads',
  ),
  "Don't touch electrical equipment during floods": GuideVisual(
    Icons.electrical_services_rounded,
    'Wet electrics',
  ),
  "Don't return home before an all-clear is issued": GuideVisual(
    Icons.home_rounded,
    'Early return',
  ),
  "Don't ignore early warnings from JPS or Bomba": GuideVisual(
    Icons.campaign_rounded,
    'Ignoring warnings',
  ),
  "Don't cross bridges covered by fast-flowing water": GuideVisual(
    Icons.water_rounded,
    'Flooded bridges',
  ),
  'Clean water (3-day supply)': GuideVisual(
    Icons.water_drop_rounded,
    'Water, 3 days',
  ),
  'Non-perishable food': GuideVisual(Icons.restaurant_rounded, 'Dry food'),
  'Waterproof bag': GuideVisual(Icons.backpack_rounded, 'Waterproof bag'),
  'Life jacket / safety vest': GuideVisual(
    Icons.support_rounded,
    'Life jacket',
  ),
  'Torch & spare batteries': GuideVisual(
    Icons.flashlight_on_rounded,
    'Torch + batteries',
  ),
  'Battery-powered radio': GuideVisual(Icons.radio_rounded, 'Radio'),
  'Personal medication': GuideVisual(Icons.medication_rounded, 'Medication'),
  'Important documents (IC copy, bank book)': GuideVisual(
    Icons.badge_rounded,
    'IC & documents',
  ),

  // ── Flash Flood ────────────────────────────────────────────────────────
  'Leave valleys, tunnels, and underpasses immediately': GuideVisual(
    Icons.exit_to_app_rounded,
    'Leave low areas',
  ),
  'Move quickly to higher ground': GuideVisual(
    Icons.terrain_rounded,
    'Higher ground',
  ),
  'Call Bomba 994 or MERS 999 if trapped': GuideVisual(
    Icons.phone_in_talk_rounded,
    'Call 994 / 999',
  ),
  'Enable weather alerts on your smartphone': GuideVisual(
    Icons.notifications_active_rounded,
    'Turn on alerts',
  ),
  'Park your vehicle in a multi-storey or elevated car park': GuideVisual(
    Icons.local_parking_rounded,
    'Park up high',
  ),
  "Don't stay in a vehicle caught in a flash flood": GuideVisual(
    Icons.directions_car_rounded,
    'Staying in the car',
  ),
  "Don't cross drains or ditches with fast-flowing water": GuideVisual(
    Icons.waves_rounded,
    'Fast drains',
  ),
  "Don't enter underground car parks during heavy rain": GuideVisual(
    Icons.garage_rounded,
    'Basement parking',
  ),
  "Don't ignore the sound of rushing water getting louder": GuideVisual(
    Icons.hearing_rounded,
    'Rushing water',
  ),
  'Emergency bag at hand': GuideVisual(Icons.backpack_rounded, 'Grab bag'),
  'Lace-up shoes (not sandals)': GuideVisual(
    Icons.hiking_rounded,
    'Lace-up shoes',
  ),
  'Torch / flashlight': GuideVisual(Icons.flashlight_on_rounded, 'Torch'),
  'Fully charged phone': GuideVisual(
    Icons.phone_android_rounded,
    'Charged phone',
  ),
  'Cash (ATMs may be out of service)': GuideVisual(
    Icons.payments_rounded,
    'Cash',
  ),

  // ── Landslide ──────────────────────────────────────────────────────────
  'Evacuate hillside and hillfoot areas immediately': GuideVisual(
    Icons.directions_run_rounded,
    'Leave the slope',
  ),
  'Report slope cracks to JKR (Public Works) or NADMA': GuideVisual(
    Icons.report_rounded,
    'Report cracks',
  ),
  'Follow designated evacuation routes set by authorities': GuideVisual(
    Icons.alt_route_rounded,
    'Evacuation route',
  ),
  'Stay alert for warning sounds: falling trees, sudden muddy water':
      GuideVisual(Icons.hearing_rounded, 'Listen for signs'),
  'Register with the village head / JPAM (Civil Defence)': GuideVisual(
    Icons.how_to_reg_rounded,
    'Register',
  ),
  "Don't stay near slopes during prolonged heavy rain": GuideVisual(
    Icons.terrain_rounded,
    'Slopes in rain',
  ),
  "Don't re-enter an area that has already had a landslide": GuideVisual(
    Icons.block_rounded,
    'Going back in',
  ),
  "Don't cross roads buried by debris": GuideVisual(
    Icons.remove_road_rounded,
    'Buried roads',
  ),
  "Don't build structures on slopes without proper approval": GuideVisual(
    Icons.construction_rounded,
    'Unapproved building',
  ),
  'Protective helmet': GuideVisual(
    Icons.sports_motorsports_rounded,
    'Helmet',
  ),
  'Emergency bag (3-day supply)': GuideVisual(
    Icons.backpack_rounded,
    'Grab bag',
  ),
  'Blanket & change of clothes': GuideVisual(
    Icons.checkroom_rounded,
    'Blanket & clothes',
  ),

  // ── Haze ───────────────────────────────────────────────────────────────
  'Wear an N95 / KN95 mask when going outdoors': GuideVisual(
    Icons.masks_rounded,
    'N95 mask out',
  ),
  'Keep all windows and doors closed': GuideVisual(
    Icons.window_rounded,
    'Close windows',
  ),
  'Use an air purifier indoors if available': GuideVisual(
    Icons.air_rounded,
    'Air purifier',
  ),
  'Drink plenty of water to stay hydrated': GuideVisual(
    Icons.local_drink_rounded,
    'Drink water',
  ),
  'Check the API at the APIMS portal or MySejahtera app': GuideVisual(
    Icons.speed_rounded,
    'Check the API',
  ),
  'Bring asthmatic patients and children to a clinic if breathing difficulties occur':
      GuideVisual(Icons.local_hospital_rounded, 'Clinic if breathless'),
  "Don't exercise outdoors when API exceeds 100": GuideVisual(
    Icons.directions_run_rounded,
    'Outdoor exercise',
  ),
  "Don't burn rubbish or crop residue during haze episodes": GuideVisual(
    Icons.local_fire_department_rounded,
    'Open burning',
  ),
  "Don't ignore symptoms of breathlessness, eye irritation, or dizziness":
      GuideVisual(Icons.sick_rounded, 'Ignoring symptoms'),
  "Don't take children or the elderly outside without proper protection":
      GuideVisual(Icons.family_restroom_rounded, 'Unmasked outings'),
  'N95 / KN95 face masks': GuideVisual(Icons.masks_rounded, 'N95 masks'),
  'Room air purifier': GuideVisual(Icons.air_rounded, 'Air purifier'),
  'Inhaler (if asthmatic)': GuideVisual(
    Icons.medication_liquid_rounded,
    'Inhaler',
  ),
  'Sufficient drinking water': GuideVisual(
    Icons.water_drop_rounded,
    'Drinking water',
  ),
  'Eye drops': GuideVisual(Icons.visibility_rounded, 'Eye drops'),
  'Thermometer': GuideVisual(Icons.thermostat_rounded, 'Thermometer'),

  // ── Fire ───────────────────────────────────────────────────────────────
  'Activate the fire alarm and shout "Fire!"': GuideVisual(
    Icons.campaign_rounded,
    'Raise the alarm',
  ),
  'Crawl low under smoke while moving towards the exit': GuideVisual(
    Icons.keyboard_double_arrow_down_rounded,
    'Crawl low',
  ),
  'Feel the door surface before opening — if hot, do not open': GuideVisual(
    Icons.sensor_door_rounded,
    'Feel the door',
  ),
  'Use stairs only — never the lift': GuideVisual(
    Icons.stairs_rounded,
    'Stairs only',
  ),
  'Close doors behind you to slow the spread of fire': GuideVisual(
    Icons.door_front_door_rounded,
    'Close doors',
  ),
  'Assemble at the designated muster point outside': GuideVisual(
    Icons.groups_rounded,
    'Muster point',
  ),
  "Don't use lifts during a fire": GuideVisual(
    Icons.elevator_rounded,
    'Lifts',
  ),
  "Don't go back inside to retrieve belongings": GuideVisual(
    Icons.luggage_rounded,
    'Going back in',
  ),
  "Don't open a hot door — fire and smoke are on the other side": GuideVisual(
    Icons.sensor_door_rounded,
    'Hot doors',
  ),
  "Don't jump from a high floor unless absolutely necessary": GuideVisual(
    Icons.apartment_rounded,
    'Jumping',
  ),
  "Don't hide inside a burning building": GuideVisual(
    Icons.visibility_off_rounded,
    'Hiding inside',
  ),
  'Home fire extinguisher (APAR)': GuideVisual(
    Icons.fire_extinguisher_rounded,
    'Extinguisher',
  ),
  'Smoke detector with spare batteries': GuideVisual(
    Icons.sensors_rounded,
    'Smoke detector',
  ),
  'Emergency escape ladder (for upper floors)': GuideVisual(
    Icons.stairs_rounded,
    'Escape ladder',
  ),
  'Face mask / wet towel': GuideVisual(Icons.masks_rounded, 'Mask / towel'),
  'Fire blanket': GuideVisual(Icons.layers_rounded, 'Fire blanket'),

  // ── Thunderstorm ───────────────────────────────────────────────────────
  'Move indoors to a concrete building or a car immediately': GuideVisual(
    Icons.home_rounded,
    'Get indoors',
  ),
  'Unplug electrical appliances and TVs': GuideVisual(
    Icons.power_off_rounded,
    'Unplug devices',
  ),
  'Stay away from windows, pipes, and metal objects': GuideVisual(
    Icons.window_rounded,
    'Away from metal',
  ),
  'If caught in an open field, crouch low with feet together': GuideVisual(
    Icons.keyboard_double_arrow_down_rounded,
    'Crouch low',
  ),
  'Get out of water immediately if swimming or kayaking': GuideVisual(
    Icons.pool_rounded,
    'Leave the water',
  ),
  'Wait 30 minutes after the last thunder before going outside': GuideVisual(
    Icons.timer_rounded,
    'Wait 30 min',
  ),
  "Don't shelter under a tree during a thunderstorm": GuideVisual(
    Icons.park_rounded,
    'Under trees',
  ),
  "Don't hold a metal umbrella or long metal object outdoors": GuideVisual(
    Icons.umbrella_rounded,
    'Metal umbrella',
  ),
  "Don't shower or use a wired phone during a storm": GuideVisual(
    Icons.shower_rounded,
    'Shower, wired phone',
  ),
  "Don't stay in a swimming pool or river": GuideVisual(
    Icons.pool_rounded,
    'Pools & rivers',
  ),
  "Don't play golf or field sports when a storm is approaching": GuideVisual(
    Icons.sports_golf_rounded,
    'Field sports',
  ),
  'Battery radio (in case of power cut)': GuideVisual(
    Icons.radio_rounded,
    'Radio',
  ),
  'Power bank': GuideVisual(Icons.battery_charging_full_rounded, 'Power bank'),
  'Candles & lighter (store in a dry place)': GuideVisual(
    Icons.light_rounded,
    'Candles & lighter',
  ),
  'First aid kit': GuideVisual(Icons.medical_services_rounded, 'First aid kit'),

  // ── Strong Winds ───────────────────────────────────────────────────────
  'Stay inside a sturdy building during strong winds': GuideVisual(
    Icons.home_rounded,
    'Stay indoors',
  ),
  'Close all windows, doors, and glass panels': GuideVisual(
    Icons.window_rounded,
    'Close windows',
  ),
  'Secure outdoor furniture, potted plants, and signboards': GuideVisual(
    Icons.yard_rounded,
    'Secure outdoors',
  ),
  'Park your car away from trees and signboards': GuideVisual(
    Icons.local_parking_rounded,
    'Park safely',
  ),
  'Monitor MetMalaysia weather forecasts': GuideVisual(
    Icons.cloud_rounded,
    'Check forecast',
  ),
  'Charge your phone and power bank in advance': GuideVisual(
    Icons.battery_charging_full_rounded,
    'Charge up',
  ),
  "Don't go outside while winds are blowing strongly": GuideVisual(
    Icons.air_rounded,
    'Going outside',
  ),
  "Don't stand near glass windows": GuideVisual(
    Icons.window_rounded,
    'Near glass',
  ),
  "Don't use an umbrella in a windstorm": GuideVisual(
    Icons.umbrella_rounded,
    'Umbrellas',
  ),
  "Don't park under trees or electricity poles": GuideVisual(
    Icons.park_rounded,
    'Trees & poles',
  ),
  "Don't let children play outside during strong winds": GuideVisual(
    Icons.child_care_rounded,
    'Kids outside',
  ),
  'Water supply (in case pipes are damaged)': GuideVisual(
    Icons.water_drop_rounded,
    'Water',
  ),
  'Dry food for 3 days': GuideVisual(Icons.restaurant_rounded, 'Dry food'),
  'Masking tape (to reinforce windows)': GuideVisual(
    Icons.healing_rounded,
    'Masking tape',
  ),

  // ── Earthquake ─────────────────────────────────────────────────────────
  'Drop, cover your head, and hold onto sturdy furniture until shaking stops':
      GuideVisual(Icons.table_restaurant_rounded, 'Drop, cover, hold'),
  'Stay away from windows, cabinets, and heavy objects that may fall':
      GuideVisual(Icons.window_rounded, 'Away from falls'),
  'If outdoors, move away from buildings, poles, and trees': GuideVisual(
    Icons.open_with_rounded,
    'Open space',
  ),
  'After shaking stops, check yourself for injuries before helping others':
      GuideVisual(Icons.healing_rounded, 'Check injuries'),
  'If near the coast, move to higher ground immediately — a tsunami may follow':
      GuideVisual(Icons.tsunami_rounded, 'Coast: go high'),
  'Listen to Radio Malaysia for official instructions': GuideVisual(
    Icons.radio_rounded,
    'Official radio',
  ),
  "Don't use lifts after shaking": GuideVisual(
    Icons.elevator_rounded,
    'Lifts',
  ),
  "Don't run outside while shaking is still happening": GuideVisual(
    Icons.directions_run_rounded,
    'Running out',
  ),
  "Don't return to the beach even if the sea suddenly recedes": GuideVisual(
    Icons.beach_access_rounded,
    'The beach',
  ),
  "Don't light matches or smoke if you smell gas": GuideVisual(
    Icons.smoking_rooms_rounded,
    'Flames near gas',
  ),
  "Don't enter damaged buildings until declared safe": GuideVisual(
    Icons.domain_disabled_rounded,
    'Damaged buildings',
  ),
  'Sturdy lace-up shoes': GuideVisual(Icons.hiking_rounded, 'Sturdy shoes'),
  'Emergency whistle': GuideVisual(Icons.sports_rounded, 'Whistle'),
  'Water supply (3-day)': GuideVisual(
    Icons.water_drop_rounded,
    'Water, 3 days',
  ),
  'Important documents in a waterproof bag': GuideVisual(
    Icons.folder_rounded,
    'Docs waterproof',
  ),
};
