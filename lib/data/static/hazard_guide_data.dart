import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';

/// The disaster-guide severity tier.
enum HazardSeverity { alert, danger }

/// Full localized content for a single disaster guide.
///
/// All guide copy, action lists, and supply lists are stored here — in the
/// data layer — so the detail page is purely presentational and never contains
/// parallel index-based arrays.
class HazardGuide {
  const HazardGuide({
    required this.index,
    required this.label,
    required this.subtitle,
    required this.quickTip,
    required this.dosList,
    required this.dontsList,
    required this.supplies,
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.severity,
  });

  final int index;
  final String label;

  /// One-line subtitle shown on the guide list card.
  final String subtitle;

  /// The highlighted "quick tip" shown at the top of the detail page.
  final String quickTip;

  final List<String> dosList;
  final List<String> dontsList;
  final List<String> supplies;

  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final HazardSeverity severity;

  bool get isDanger => severity == HazardSeverity.danger;
  String get severityLabel => isDanger ? 'Danger' : 'Alert';

  /// Resolves the icon tile background for the current brightness.
  Color resolveTileBg(Brightness brightness) => brightness == Brightness.dark
      ? iconColor.withValues(alpha: 0.18)
      : bgColor;
}

/// The canonical, ordered list of Malaysia-relevant hazard guides.
///
/// Ordered from most to least frequent hazard in Malaysia:
///   0 – Flood          — most common disaster
///   1 – Flash Flood    — sudden urban / hill floods
///   2 – Landslide      — common on hilly terrain after prolonged rain
///   3 – Haze           — seasonal transboundary smoke (Aug–Oct)
///   4 – Fire           — structural & forest fires
///   5 – Thunderstorm   — year-round equatorial storms
///   6 – Strong Winds   — NE & SW monsoon gusts
///   7 – Earthquake     — low frequency but high consequence (Sabah / coasts)
const List<HazardGuide> kHazardGuides = [
  // ── 0 · Flood ────────────────────────────────────────────────────────────
  HazardGuide(
    index: 0,
    label: 'Flood',
    // BM: Naik ke tempat tinggi segera. Elak jalan banjir.
    subtitle: 'Move to higher ground immediately. Avoid flooded roads.',
    // BM: Banjir adalah bencana paling kerap di Malaysia. Pantau amaran JPS
    //     (Jabatan Pengairan & Saliran) dan segera berpindah ke zon selamat
    //     atau pusat pemindahan apabila tahap amaran dikeluarkan.
    quickTip:
        'Flooding is Malaysia\'s most frequent disaster. Monitor alerts from '
        'JPS (Department of Irrigation & Drainage) and move to a safe zone or '
        'evacuation centre as soon as a warning is issued.',
    dosList: [
      // BM: Berpindah ke tempat tinggi sebelum air naik
      'Move to higher ground before water rises',
      // BM: Tutup pili utama air, gas dan suis elektrik
      'Turn off the main water, gas, and electricity supply',
      // BM: Bawa dokumen penting dalam beg kalis air
      'Keep important documents in a waterproof bag',
      // BM: Pantau Radio Malaysia / Bernama untuk maklumat terkini
      'Monitor Radio Malaysia / Bernama for the latest updates',
      // BM: Ikut arahan penguatkuasa dan pihak berkuasa tempatan
      'Follow instructions from authorities and local enforcement',
      // BM: Bantu jiran-jiran warga emas atau kurang upaya berpindah
      'Help elderly or disabled neighbours to evacuate',
    ],
    dontsList: [
      // BM: Jangan memandu melalui jalan yang dinaiki air
      "Don't drive through flooded roads",
      // BM: Jangan sentuh peralatan elektrik ketika banjir
      "Don't touch electrical equipment during floods",
      // BM: Jangan balik ke rumah sebelum arahan selamat dikeluarkan
      "Don't return home before an all-clear is issued",
      // BM: Jangan abaikan amaran awal JPS atau Bomba
      "Don't ignore early warnings from JPS or Bomba",
      // BM: Jangan rentas jambatan yang diliputi air deras
      "Don't cross bridges covered by fast-flowing water",
    ],
    supplies: [
      // BM: Air bersih (3 hari)
      'Clean water (3-day supply)',
      // BM: Bekalan makanan kering
      'Non-perishable food',
      // BM: Beg kalis air
      'Waterproof bag',
      // BM: Jaket keselamatan / life jacket
      'Life jacket / safety vest',
      // BM: Lampu suluh & bateri
      'Torch & spare batteries',
      // BM: Radio bateri
      'Battery-powered radio',
      // BM: Ubat-ubatan peribadi
      'Personal medication',
      // BM: Dokumen penting (salinan IC, buku bank)
      'Important documents (IC copy, bank book)',
    ],
    icon: Icons.water_rounded,
    iconColor: AppColors.hazardFloodIcon,
    bgColor: AppColors.hazardFloodBg,
    severity: HazardSeverity.alert,
  ),

  // ── 1 · Flash Flood ──────────────────────────────────────────────────────
  HazardGuide(
    index: 1,
    label: 'Flash Flood',
    // BM: Berlaku mengejut dalam masa sejam. Bergerak segera.
    subtitle: 'Strikes within an hour. Move out immediately.',
    // BM: Banjir kilat boleh berlaku dalam masa 30–60 minit selepas hujan lebat,
    //     terutama di kawasan bandar rendah dan lereng bukit.
    //     Jangan tunggu — keluar segera apabila paras air mula naik dengan cepat.
    quickTip:
        'Flash floods can develop in as little as 30–60 minutes after heavy '
        'rain, especially in low-lying urban areas and hillsides. '
        'Don\'t wait — leave immediately once water starts rising rapidly.',
    dosList: [
      // BM: Keluar segera dari kawasan lembah, terowong dan bawah jambatan
      'Leave valleys, tunnels, and underpasses immediately',
      // BM: Bergerak ke kawasan tinggi dengan cepat
      'Move quickly to higher ground',
      // BM: Hubungi Bomba 994 atau MERS 999 jika terperangkap
      'Call Bomba 994 or MERS 999 if trapped',
      // BM: Pasang makluman cuaca di telefon pintar anda
      'Enable weather alerts on your smartphone',
      // BM: Letak kereta di tempat parkir bertingkat atau kawasan tinggi
      'Park your vehicle in a multi-storey or elevated car park',
    ],
    dontsList: [
      // BM: Jangan duduk dalam kereta yang tersangkut dalam banjir kilat
      "Don't stay in a vehicle caught in a flash flood",
      // BM: Jangan rentas longkang atau parit yang sedang mengalir deras
      "Don't cross drains or ditches with fast-flowing water",
      // BM: Jangan masuk ke tempat parkir bawah tanah semasa hujan lebat
      "Don't enter underground car parks during heavy rain",
      // BM: Jangan abaikan bunyi gemuruh air yang semakin kuat
      "Don't ignore the sound of rushing water getting louder",
    ],
    supplies: [
      // BM: Beg kecemasan sedia di tangan
      'Emergency bag at hand',
      // BM: Kasut bertali (bukan sandal)
      'Lace-up shoes (not sandals)',
      // BM: Lampu suluh
      'Torch / flashlight',
      // BM: Telefon bercas penuh
      'Fully charged phone',
      // BM: Wang tunai (ATM mungkin rosak)
      'Cash (ATMs may be out of service)',
    ],
    icon: Icons.flood_rounded,
    iconColor: AppColors.hazardFloodIcon,
    bgColor: AppColors.hazardFloodBg,
    severity: HazardSeverity.danger,
  ),

  // ── 2 · Landslide ────────────────────────────────────────────────────────
  HazardGuide(
    index: 2,
    label: 'Landslide',
    // BM: Tanah runtuh berlaku pantas. Jauhi lereng bukit.
    subtitle: 'Moves fast with no warning. Stay away from slopes.',
    // BM: Tanah runtuh sering berlaku selepas hujan berterusan selama lebih
    //     6 jam di kawasan cerun bukit. Perhatikan tanda seperti retakan dinding,
    //     pokok condong, atau air berlumpur keluar dari tanah secara tiba-tiba.
    quickTip:
        'Landslides often occur after more than 6 hours of continuous rain on '
        'hillside slopes. Watch for warning signs: wall cracks, tilting trees, '
        'or muddy water seeping from the ground unexpectedly.',
    dosList: [
      // BM: Segera beredar dari kawasan lereng dan kaki bukit
      'Evacuate hillside and hillfoot areas immediately',
      // BM: Hubungi JKR atau NADMA jika nampak retakan cerun
      'Report slope cracks to JKR (Public Works) or NADMA',
      // BM: Ikuti laluan pemindahan yang ditetapkan pihak berkuasa
      'Follow designated evacuation routes set by authorities',
      // BM: Perhatikan tanda amaran: bunyi pokok tumbang, air berlumpur tiba-tiba
      'Stay alert for warning sounds: falling trees, sudden muddy water',
      // BM: Daftar dengan Ketua Kampung / JPAM setempat
      'Register with the village head / JPAM (Civil Defence)',
    ],
    dontsList: [
      // BM: Jangan tinggal berhampiran cerun semasa hujan lebat berterusan
      "Don't stay near slopes during prolonged heavy rain",
      // BM: Jangan masuk semula ke kawasan yang telah mengalami tanah runtuh
      "Don't re-enter an area that has already had a landslide",
      // BM: Jangan menyeberangi jalan yang ditimbus tanah runtuh
      "Don't cross roads buried by debris",
      // BM: Jangan bina bangunan atau pokok di cerun tanpa kelulusan
      "Don't build structures on slopes without proper approval",
    ],
    supplies: [
      // BM: Topi keledar pelindung
      'Protective helmet',
      // BM: Beg kecemasan (3 hari)
      'Emergency bag (3-day supply)',
      // BM: Selimut & pakaian tukar
      'Blanket & change of clothes',
      // BM: Radio bateri
      'Battery-powered radio',
      // BM: Lampu suluh
      'Torch / flashlight',
      // BM: Ubat-ubatan peribadi
      'Personal medication',
    ],
    icon: Icons.landscape_rounded,
    iconColor: AppColors.hazardLandslideIcon,
    bgColor: AppColors.hazardLandslideBg,
    severity: HazardSeverity.danger,
  ),

  // ── 3 · Haze ─────────────────────────────────────────────────────────────
  HazardGuide(
    index: 3,
    label: 'Haze',
    // BM: Jerebu memudaratkan kesihatan. Pakai pelitup muka.
    subtitle: 'Haze harms your health. Wear a face mask outdoors.',
    // BM: Jerebu berpunca daripada pembakaran hutan di Sumatera & Kalimantan
    //     dan lazimnya melanda Malaysia Barat pada Ogos–Oktober. Pantau Indeks
    //     Pencemaran Udara (IPU) di portal APIMS — tahap melebihi 200 (sangat
    //     tidak sihat) memerlukan tindakan segera.
    quickTip:
        'Haze originates from peatland fires in Sumatra & Kalimantan and '
        'typically affects Peninsular Malaysia from August to October. '
        'Check the Air Pollution Index (API) on the APIMS portal — '
        'a reading above 200 (Very Unhealthy) requires immediate action.',
    dosList: [
      // BM: Pakai pelitup muka N95 / KN95 ketika keluar
      'Wear an N95 / KN95 mask when going outdoors',
      // BM: Tutup semua tingkap dan pintu rumah
      'Keep all windows and doors closed',
      // BM: Gunakan penapis udara (air purifier) jika ada
      'Use an air purifier indoors if available',
      // BM: Minum air yang banyak untuk kekal terhidrat
      'Drink plenty of water to stay hydrated',
      // BM: Semak IPU di portal APIMS atau MySejahtera
      'Check the API at the APIMS portal or MySejahtera app',
      // BM: Bawa pesakit asma & kanak-kanak ke klinik jika sesak nafas
      'Bring asthmatic patients and children to a clinic if breathing difficulties occur',
    ],
    dontsList: [
      // BM: Jangan beriadah di luar apabila IPU melebihi 100
      "Don't exercise outdoors when API exceeds 100",
      // BM: Jangan bakar sampah atau sekam semasa jerebu
      "Don't burn rubbish or crop residue during haze episodes",
      // BM: Jangan abaikan gejala sesak nafas, pedih mata atau pening
      "Don't ignore symptoms of breathlessness, eye irritation, or dizziness",
      // BM: Jangan bawa kanak-kanak & warga emas keluar tanpa pelindung
      "Don't take children or the elderly outside without proper protection",
    ],
    supplies: [
      // BM: Pelitup muka N95 / KN95
      'N95 / KN95 face masks',
      // BM: Penapis udara bilik
      'Room air purifier',
      // BM: Ubat penyedutan (inhaler) jika ada asma
      'Inhaler (if asthmatic)',
      // BM: Air mineral mencukupi
      'Sufficient drinking water',
      // BM: Titis mata (eye drops)
      'Eye drops',
      // BM: Termometer
      'Thermometer',
    ],
    icon: Icons.cloud_rounded,
    iconColor: AppColors.hazardHazeIcon,
    bgColor: AppColors.hazardHazeBg,
    severity: HazardSeverity.alert,
  ),

  // ── 4 · Fire ─────────────────────────────────────────────────────────────
  HazardGuide(
    index: 4,
    label: 'Fire',
    // BM: Merunduk di bawah asap dan keluar segera.
    subtitle: 'Stay low under smoke and get out fast.',
    // BM: Dalam kebakaran bangunan, asap lebih membahayakan daripada api itu
    //     sendiri. Merunduk kerana udara bersih berada lebih rendah. Rasa pintu
    //     sebelum membukanya — jika panas, cari laluan alternatif.
    quickTip:
        'In a building fire, smoke is more deadly than the flames themselves. '
        'Crawl low where the air is cleaner. Always feel a door before '
        'opening it — if it\'s hot, find an alternative exit.',
    dosList: [
      // BM: Aktifkan penggera kebakaran dan jerit "Kebakaran!"
      'Activate the fire alarm and shout "Fire!"',
      // BM: Merunduk rendah di bawah asap semasa bergerak keluar
      'Crawl low under smoke while moving towards the exit',
      // BM: Rasa permukaan pintu sebelum membuka — jika panas, jangan buka
      'Feel the door surface before opening — if hot, do not open',
      // BM: Gunakan tangga sahaja, bukan lif
      'Use stairs only — never the lift',
      // BM: Tutup pintu di belakang anda untuk melambatkan merebaknya api
      'Close doors behind you to slow the spread of fire',
      // BM: Berkumpul di titik pemasangan yang ditetapkan di luar bangunan
      'Assemble at the designated muster point outside',
    ],
    dontsList: [
      // BM: Jangan guna lif semasa kebakaran
      "Don't use lifts during a fire",
      // BM: Jangan kembali masuk untuk ambil barang
      "Don't go back inside to retrieve belongings",
      // BM: Jangan buka pintu yang panas — api dan asap di sebelah sana
      "Don't open a hot door — fire and smoke are on the other side",
      // BM: Jangan terjun dari tingkat yang tinggi kecuali terpaksa
      "Don't jump from a high floor unless absolutely necessary",
      // BM: Jangan sembunyikan diri dalam bangunan yang terbakar
      "Don't hide inside a burning building",
    ],
    supplies: [
      // BM: Alat pemadam api (APAR) di rumah
      'Home fire extinguisher (APAR)',
      // BM: Pengesan asap & bateri ganti
      'Smoke detector with spare batteries',
      // BM: Tangga kecemasan (untuk rumah bertingkat)
      'Emergency escape ladder (for upper floors)',
      // BM: Pelitup muka / tuala basah
      'Face mask / wet towel',
      // BM: Lampu suluh
      'Torch / flashlight',
      // BM: Selimut api (fire blanket)
      'Fire blanket',
    ],
    icon: Icons.local_fire_department_rounded,
    iconColor: AppColors.hazardFireIcon,
    bgColor: AppColors.hazardFireBg,
    severity: HazardSeverity.alert,
  ),

  // ── 5 · Thunderstorm / Lightning ─────────────────────────────────────────
  HazardGuide(
    index: 5,
    label: 'Thunderstorm',
    // BM: Masuk ke bangunan segera. Jauhi pokok dan tiang.
    subtitle: 'Seek shelter immediately. Stay away from trees and poles.',
    // BM: Malaysia merekod antara kadar petir tertinggi di dunia. Apabila
    //     mendengar guruh, kira saat sehingga kilat — jika kurang 30 saat,
    //     cari perlindungan segera. "Peraturan 30/30": berteduh 30 minit
    //     selepas guruh terakhir kedengaran.
    quickTip:
        'Malaysia records one of the highest lightning rates in the world. '
        'When you hear thunder, count the seconds to the lightning flash — '
        'if less than 30 seconds, seek shelter immediately. '
        '"30/30 Rule": shelter for 30 minutes after the last thunder.',
    dosList: [
      // BM: Masuk ke bangunan konkrit atau kereta segera
      'Move indoors to a concrete building or a car immediately',
      // BM: Cabut palam peralatan elektrik dan TV
      'Unplug electrical appliances and TVs',
      // BM: Elak tingkap, paip dan objek logam
      'Stay away from windows, pipes, and metal objects',
      // BM: Jika terjebak di padang terbuka, berlutut rendah dengan kaki rapat
      'If caught in an open field, crouch low with feet together',
      // BM: Jika berenang atau berkayak, keluar dari air segera
      'Get out of water immediately if swimming or kayaking',
      // BM: Tunggu 30 minit selepas guruh terakhir sebelum keluar
      'Wait 30 minutes after the last thunder before going outside',
    ],
    dontsList: [
      // BM: Jangan berteduh di bawah pokok ketika ribut petir
      "Don't shelter under a tree during a thunderstorm",
      // BM: Jangan pegang payung besi atau objek logam panjang di luar
      "Don't hold a metal umbrella or long metal object outdoors",
      // BM: Jangan mandi atau guna telefon berwayar semasa ribut
      "Don't shower or use a wired phone during a storm",
      // BM: Jangan tinggal di dalam kolam renang atau sungai
      "Don't stay in a swimming pool or river",
      // BM: Jangan bermain golf atau sukan padang semasa ribut mendatang
      "Don't play golf or field sports when a storm is approaching",
    ],
    supplies: [
      // BM: Radio bateri (jika bekalan elektrik terputus)
      'Battery radio (in case of power cut)',
      // BM: Lampu suluh
      'Torch / flashlight',
      // BM: Power bank
      'Power bank',
      // BM: Lilin & mancis (simpan di tempat kering)
      'Candles & lighter (store in a dry place)',
      // BM: Kit pertolongan cemas
      'First aid kit',
    ],
    icon: Icons.bolt_rounded,
    iconColor: AppColors.hazardLightningIcon,
    bgColor: AppColors.hazardLightningBg,
    severity: HazardSeverity.alert,
  ),

  // ── 6 · Strong Winds / Monsoon ───────────────────────────────────────────
  HazardGuide(
    index: 6,
    label: 'Strong Winds',
    // BM: Kekal di dalam. Amankan semua objek luar.
    subtitle: 'Stay indoors and secure all outdoor objects.',
    // BM: Angin kencang Monsun Timur Laut (November–Mac) dan Barat Daya
    //     (Mei–September) boleh menyebabkan kerosakan serius. Daftar bekalan
    //     kecemasan sebelum musim monsun tiba dan ikat kuat semua objek di luar.
    quickTip:
        'Strong winds from the Northeast Monsoon (Nov–Mar) and Southwest '
        'Monsoon (May–Sep) can cause serious damage. Stock emergency supplies '
        'before the monsoon season and secure all outdoor objects in advance.',
    dosList: [
      // BM: Kekal di dalam bangunan kukuh semasa angin kencang
      'Stay inside a sturdy building during strong winds',
      // BM: Tutup semua tingkap, pintu dan cermin tingkap
      'Close all windows, doors, and glass panels',
      // BM: Amankan perabot luar, pasu bunga dan papan tanda
      'Secure outdoor furniture, potted plants, and signboards',
      // BM: Parkir kereta jauh dari pokok dan papan tanda
      'Park your car away from trees and signboards',
      // BM: Pantau ramalan cuaca MetMalaysia
      'Monitor MetMalaysia weather forecasts',
      // BM: Cas telefon dan Power Bank anda lebih awal
      'Charge your phone and power bank in advance',
    ],
    dontsList: [
      // BM: Jangan keluar semasa angin sedang bertiup kencang
      "Don't go outside while winds are blowing strongly",
      // BM: Jangan berdiri berhampiran tingkap kaca
      "Don't stand near glass windows",
      // BM: Jangan gunakan payung ketika angin ribut
      "Don't use an umbrella in a windstorm",
      // BM: Jangan parkir di bawah pokok atau tiang elektrik
      "Don't park under trees or electricity poles",
      // BM: Jangan biar kanak-kanak bermain di luar semasa angin kencang
      "Don't let children play outside during strong winds",
    ],
    supplies: [
      // BM: Lampu suluh & bateri
      'Torch & spare batteries',
      // BM: Radio bateri
      'Battery-powered radio',
      // BM: Kit pertolongan cemas
      'First aid kit',
      // BM: Bekalan air (jika paip rosak)
      'Water supply (in case pipes are damaged)',
      // BM: Makanan kering untuk 3 hari
      'Dry food for 3 days',
      // BM: Pita selotip (untuk tetingkap)
      'Masking tape (to reinforce windows)',
    ],
    icon: Icons.air_rounded,
    iconColor: AppColors.hazardWindIcon,
    bgColor: AppColors.hazardWindBg,
    severity: HazardSeverity.alert,
  ),

  // ── 7 · Earthquake / Tsunami ─────────────────────────────────────────────
  HazardGuide(
    index: 7,
    label: 'Earthquake',
    // BM: Tunduk, lindung, pegang. Bergerak ke kawasan tinggi selepas.
    subtitle: 'Drop, cover, hold on. Move to high ground afterwards.',
    // BM: Walaupun Malaysia tidak berada di atas sempadan plat tektonik utama,
    //     gempa bumi terasa dari Sumatera dan Filipina. Sabah turut mengalami
    //     gempabumi tempatan. Jika berada di pantai dan tanah bergegar kuat,
    //     bergerak ke kawasan tinggi segera tanpa menunggu amaran tsunami.
    quickTip:
        'Although Malaysia is not on a major tectonic plate boundary, '
        'tremors from Sumatra and the Philippines are frequently felt here. '
        'Sabah also experiences local earthquakes. If you are on the coast '
        'and strong shaking occurs, move to high ground immediately — '
        'do not wait for a tsunami warning.',
    dosList: [
      // BM: Tunduk, lindungi kepala dan pegang perabot kukuh sehingga gegaran berhenti
      'Drop, cover your head, and hold onto sturdy furniture until shaking stops',
      // BM: Jauhi tingkap, almari dan objek berat yang boleh jatuh
      'Stay away from windows, cabinets, and heavy objects that may fall',
      // BM: Jika di luar, bergerak jauh dari bangunan, tiang dan pokok
      'If outdoors, move away from buildings, poles, and trees',
      // BM: Selepas gempa, semak kecederaan diri sebelum membantu orang lain
      'After shaking stops, check yourself for injuries before helping others',
      // BM: Jika di kawasan pantai, terus bergerak ke kawasan tinggi — tsunami mungkin ikuti
      'If near the coast, move to higher ground immediately — a tsunami may follow',
      // BM: Dengar Radio Malaysia untuk arahan pihak berkuasa
      'Listen to Radio Malaysia for official instructions',
    ],
    dontsList: [
      // BM: Jangan gunakan lif selepas gegaran
      "Don't use lifts after shaking",
      // BM: Jangan lari keluar semasa gegaran masih berlaku
      "Don't run outside while shaking is still happening",
      // BM: Jangan kembali ke pantai walaupun air surut tiba-tiba
      "Don't return to the beach even if the sea suddenly recedes",
      // BM: Jangan nyalakan mancis atau rokok jika bau gas
      "Don't light matches or smoke if you smell gas",
      // BM: Jangan masuk ke bangunan yang rosak sebelum diisytiharkan selamat
      "Don't enter damaged buildings until declared safe",
    ],
    supplies: [
      // BM: Kit pertolongan cemas
      'First aid kit',
      // BM: Kasut kukuh bertali
      'Sturdy lace-up shoes',
      // BM: Wisel kecemasan (peluit)
      'Emergency whistle',
      // BM: Lampu suluh & bateri
      'Torch & spare batteries',
      // BM: Bekalan air untuk 3 hari
      'Water supply (3-day)',
      // BM: Dokumen penting dalam beg kalis air
      'Important documents in a waterproof bag',
      // BM: Radio bateri
      'Battery-powered radio',
    ],
    icon: Icons.public_rounded,
    iconColor: AppColors.hazardQuakeIcon,
    bgColor: AppColors.hazardQuakeBg,
    severity: HazardSeverity.danger,
  ),
];
