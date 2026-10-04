import 'package:vanguard_mobile/data/model/home/safety_guide.dart';

/// Compile-time static safety guide content for all supported disaster types.
///
/// All content is `const` — there is no network request, no async code and no
/// loading state. Offline availability is guaranteed structurally.
///
/// Every entry contains exactly three [GuidePhase] objects labelled
/// `'Before'`, `'During'` and `'After'` in that order. Content is localized for
/// Malaysia — referencing NADMA, Bomba/JBPM (Fire & Rescue), APM (Civil
/// Defence), PPS evacuation centres, JPS river-level alerts, MetMalaysia
/// warnings, the DOE API haze index, TNB power lines and the 999 emergency
/// line — and reflects the Northeast (Nov–Mar) and Southwest monsoon seasons.
class SafetyGuideData {
  SafetyGuideData._();

  static const Map<String, SafetyGuideContent> _data = {
    'Flood': _flood,
    'Flash Flood': _flashFlood,
    'Landslide': _landslide,
    'Severe Storm': _severeStorm,
    'Forest Fire': _forestFire,
    'Earthquake': _earthquake,
    'Tsunami': _tsunami,
    'Tropical Cyclone': _tropicalCyclone,
  };

  /// Returns non-null for all supported disaster types, `null` otherwise.
  static SafetyGuideContent? get(String disasterType) => _data[disasterType];

  /// All supported disaster type keys, in declaration order.
  static List<String> get allTypes => _data.keys.toList();

  // ── Static content definitions ────────────────────────────────────────────

  static const _flood = SafetyGuideContent(
    disasterType: 'Flood',
    iconAsset: 'assets/images/flood_icon.png',
    phases: [
      GuidePhase(
        label: 'Before',
        steps: [
          'During the Northeast Monsoon (Nov–Mar), monitor JPS river-level (paras air) alerts for rivers near you, especially in Kelantan, Terengganu, Pahang and Johor.',
          'Keep MyKad, insurance papers and cash sealed in a waterproof bag stored above expected water levels.',
          'Prepare a 3-day emergency kit: drinking water, non-perishable food, torch, power bank, medication and a first aid kit.',
          'Identify your nearest Pusat Pemindahan Sementara (PPS) evacuation centre and the safest route to reach it on foot.',
          'Move electrical appliances, documents and valuables to the highest floor or shelving available.',
        ],
      ),
      GuidePhase(
        label: 'During',
        steps: [
          'Move to higher ground the moment water starts rising. Do not wait for an official evacuation order.',
          'Never walk or drive through floodwater. Just 15 cm of moving water can sweep an adult off their feet.',
          'Switch off electricity, gas and water at the mains before you leave the house.',
          'Monitor NADMA and JBPM (Bomba) alerts on radio or phone, and call 999 if you are trapped.',
        ],
      ),
      GuidePhase(
        label: 'After',
        steps: [
          'Return home only after authorities confirm the area is safe to re-enter.',
          'Photograph all damage before cleaning up, for insurance and disaster relief claims.',
          'Boil or treat tap water before drinking until the supply is officially declared safe.',
          'Watch for hazards left behind: weakened structures, live wires, mud and displaced snakes.',
        ],
      ),
    ],
  );

  static const _flashFlood = SafetyGuideContent(
    disasterType: 'Flash Flood',
    iconAsset: 'assets/images/flash_flood_icon.png',
    phases: [
      GuidePhase(
        label: 'Before',
        steps: [
          'Avoid camping, parking or building near rivers, streams and stormwater drains prone to sudden surges.',
          'Enable weather warnings from MetMalaysia and keep your phone charged during heavy rain.',
          'Plan an escape route to higher ground that does not require crossing any waterway.',
          'Keep shoes, a torch and your emergency kit within reach so you can leave in seconds.',
        ],
      ),
      GuidePhase(
        label: 'During',
        steps: [
          'Get to higher ground immediately. Flash floods can rise metres within minutes and give little warning.',
          'Abandon your vehicle if water is rising around it and move to high ground on foot.',
          'Stay clear of monsoon drains, underpasses and low-lying roads that fill rapidly.',
          'Call 999 for Bomba rescue if trapped, and keep others informed of your location.',
        ],
      ),
      GuidePhase(
        label: 'After',
        steps: [
          'Wait for the all-clear before returning; a second surge can follow the first.',
          'Do not drive across roads still covered by water, as the surface underneath may be washed away.',
          'Check on neighbours, especially the elderly, children and anyone with disabilities.',
          'Discard food and bottled water that has come into contact with floodwater.',
        ],
      ),
    ],
  );

  static const _landslide = SafetyGuideContent(
    disasterType: 'Landslide',
    iconAsset: 'assets/images/landslide_icon.png',
    phases: [
      GuidePhase(
        label: 'Before',
        steps: [
          'Learn the warning signs: new cracks in slopes or walls, tilting trees, and doors that suddenly jam.',
          'Avoid building or sleeping directly below steep, saturated hillsides during the monsoon season.',
          'Report unusual ground movement or water seepage to your local authority (PBT) early.',
          'Prepare a grab bag and agree a family meeting point away from the slope.',
        ],
      ),
      GuidePhase(
        label: 'During',
        steps: [
          'Evacuate the slope area immediately if you hear rumbling or see moving debris.',
          'Move sideways, away from the path of the slide, rather than trying to outrun it downhill.',
          'If escape is impossible, curl into a tight ball and protect your head.',
          'Call 999 to alert Bomba and report anyone who may be buried or trapped.',
        ],
      ),
      GuidePhase(
        label: 'After',
        steps: [
          'Stay away from the slide area; further slips are common after the first movement.',
          'Watch for damaged roads, broken utility lines and flooding caused by blocked drainage.',
          'Help direct rescuers to trapped people but do not attempt heavy digging yourself.',
          'Have the slope inspected by engineers before returning to any affected building.',
        ],
      ),
    ],
  );

  static const _severeStorm = SafetyGuideContent(
    disasterType: 'Severe Storm',
    iconAsset: 'assets/images/severe_storm_icon.png',
    phases: [
      GuidePhase(
        label: 'Before',
        steps: [
          'Secure or bring indoors loose items such as pots, signboards and furniture that wind can turn into projectiles.',
          'Trim weak tree branches near your home and clear roof gutters and drains.',
          'Charge phones and power banks and keep torches ready in case of power loss.',
          'Follow MetMalaysia thunderstorm and strong-wind warnings and share them with family.',
        ],
      ),
      GuidePhase(
        label: 'During',
        steps: [
          'Stay indoors away from windows; shelter in an interior room on the lowest safe floor.',
          'Unplug sensitive electronics and avoid using wired appliances during lightning.',
          'Do not shelter under trees or beside metal structures if caught outside.',
          'If driving, slow down, switch on lights and pull over safely away from trees and poles.',
        ],
      ),
      GuidePhase(
        label: 'After',
        steps: [
          'Keep away from fallen or hanging power lines and report them to TNB and 999.',
          'Check your home for structural, roof and window damage before moving back in.',
          'Avoid flooded roads and debris left by the storm.',
          'Photograph damage for insurance and assist neighbours who need help.',
        ],
      ),
    ],
  );

  static const _forestFire = SafetyGuideContent(
    disasterType: 'Forest Fire',
    iconAsset: 'assets/images/forest_fire_icon.png',
    phases: [
      GuidePhase(
        label: 'Before',
        steps: [
          'Clear dry leaves, brush and flammable material within a defensible space around your home — peat-soil fires in Selangor, Sarawak and Pahang spread underground and flare up in dry spells.',
          'Prepare N95 masks and keep an emergency kit and important documents ready to grab.',
          'Monitor the DOE Air Pollutant Index (API) and Bomba/JBPM fire advisories during the Southwest Monsoon (May–Sep) haze season.',
          'Agree an evacuation route and meeting point, and keep vehicles fuelled and facing outward.',
        ],
      ),
      GuidePhase(
        label: 'During',
        steps: [
          'Evacuate early when advised; do not wait until flames or heavy smoke are visible.',
          'Wear an N95 mask and cover exposed skin to reduce smoke and ember injury.',
          'Close all windows, doors and vents to slow smoke entering the building.',
          'Call 999 to report the fire and follow Bomba and NADMA instructions.',
        ],
      ),
      GuidePhase(
        label: 'After',
        steps: [
          'Return only when authorities confirm the area is safe; hotspots can reignite.',
          'Watch for smouldering ground, ash pits and weakened trees that may fall.',
          'Ventilate your home and keep monitoring air quality before spending long periods indoors.',
          'Document damage and check that utilities are safe before switching them back on.',
        ],
      ),
    ],
  );

  static const _earthquake = SafetyGuideContent(
    disasterType: 'Earthquake',
    iconAsset: 'assets/images/earthquake_icon.png',
    phases: [
      GuidePhase(
        label: 'Before',
        steps: [
          'Secure tall furniture, water heaters and heavy shelves to walls so they cannot topple.',
          'Identify safe spots in each room: under sturdy tables or against interior load-bearing walls.',
          'Prepare an emergency kit with water, food, torch, whistle and a first aid kit.',
          'Practise the Drop, Cover and Hold On drill with your household.',
        ],
      ),
      GuidePhase(
        label: 'During',
        steps: [
          'Drop to the ground, take cover under sturdy furniture and hold on until shaking stops.',
          'Stay indoors and away from windows, mirrors and anything that could fall.',
          'If outdoors, move to an open area away from buildings, trees, walls and power lines.',
          'If in a vehicle, stop in a clear area and remain inside until the shaking ends.',
        ],
      ),
      GuidePhase(
        label: 'After',
        steps: [
          'Expect aftershocks; Drop, Cover and Hold On again when they strike.',
          'Check yourself and others for injuries and give first aid where safe to do so.',
          'Leave damaged buildings carefully and watch for gas leaks, spills and broken glass.',
          'Call 999 for emergencies and follow NADMA and Bomba updates.',
        ],
      ),
    ],
  );

  static const _tsunami = SafetyGuideContent(
    disasterType: 'Tsunami',
    iconAsset: 'assets/images/tsunami_icon.png',
    phases: [
      GuidePhase(
        label: 'Before',
        steps: [
          'If you live near the coast, know the tsunami evacuation route to high ground inland.',
          'Register for MetMalaysia tsunami alerts and identify the nearest siren tower.',
          'Prepare a lightweight grab bag so your family can move quickly on foot.',
          'Agree a family meeting point on high ground well away from the shoreline.',
        ],
      ),
      GuidePhase(
        label: 'During',
        steps: [
          'Treat strong coastal shaking or a sudden retreat of the sea as a natural warning; move inland at once.',
          'Head for high ground or the upper floors of a strong building immediately, on foot if roads are jammed.',
          'Do not go to the beach to watch the waves, and never return for belongings.',
          'Follow official siren and NADMA instructions and keep moving away from the coast.',
        ],
      ),
      GuidePhase(
        label: 'After',
        steps: [
          'Stay on high ground; tsunamis arrive as a series of waves and later ones can be larger.',
          'Wait for the official all-clear before returning toward the coast.',
          'Avoid floodwater, debris and damaged buildings, which may hide serious hazards.',
          'Help injured people where safe and report those missing to rescuers and 999.',
        ],
      ),
    ],
  );

  static const _tropicalCyclone = SafetyGuideContent(
    disasterType: 'Tropical Cyclone',
    iconAsset: 'assets/images/tropical_cyclone_icon.png',
    phases: [
      GuidePhase(
        label: 'Before',
        steps: [
          'Track the storm through MetMalaysia and NADMA advisories and note the expected landfall time.',
          'Reinforce windows and doors, and secure or store loose outdoor items that wind can hurl.',
          'Stock several days of water, food, medication, torches and power banks.',
          'Fuel your vehicle and know your nearest PPS evacuation centre and route.',
        ],
      ),
      GuidePhase(
        label: 'During',
        steps: [
          'Stay indoors in the strongest, most interior part of the building away from windows.',
          'Do not go outside during a lull; it may be the calm eye, with violent winds still to come.',
          'Avoid coastal and low-lying areas at risk of storm surge and flooding.',
          'Keep listening to official broadcasts and call 999 only for genuine emergencies.',
        ],
      ),
      GuidePhase(
        label: 'After',
        steps: [
          'Wait for the official all-clear before going outdoors or returning home.',
          'Avoid fallen power lines, flooded roads and weakened trees and structures.',
          'Use torches rather than candles until you confirm there is no gas leak.',
          'Photograph damage for insurance and check on vulnerable neighbours.',
        ],
      ),
    ],
  );
}
