import 'dart:async';
import 'dart:math';
import 'package:flutter_bloc/flutter_bloc.dart';

// Data Models
class SocialPost {
  final String id;
  final String text;
  final DateTime timestamp;
  final String username;
  final String location;
  final String? mediaUrl;
  final String? mediaType;
  final bool isAI;
  final String source;
  final double? riskScore;
  final String? sentiment;
  final double? confidence;
  final bool isProcessed;

  SocialPost({
    required this.id,
    required this.text,
    required this.timestamp,
    required this.username,
    required this.location,
    this.mediaUrl,
    this.mediaType,
    this.isAI = false,
    required this.source,
    this.riskScore,
    this.sentiment,
    this.confidence,
    this.isProcessed = false,
  });

  SocialPost copyWith({
    String? id,
    String? text,
    DateTime? timestamp,
    String? username,
    String? location,
    String? mediaUrl,
    String? mediaType,
    bool? isAI,
    String? source,
    double? riskScore,
    String? sentiment,
    double? confidence,
    bool? isProcessed,
  }) {
    return SocialPost(
      id: id ?? this.id,
      text: text ?? this.text,
      timestamp: timestamp ?? this.timestamp,
      username: username ?? this.username,
      location: location ?? this.location,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      mediaType: mediaType ?? this.mediaType,
      isAI: isAI ?? this.isAI,
      source: source ?? this.source,
      riskScore: riskScore ?? this.riskScore,
      sentiment: sentiment ?? this.sentiment,
      confidence: confidence ?? this.confidence,
      isProcessed: isProcessed ?? this.isProcessed,
    );
  }
}

class AnalysisResult {
  final double riskScore;
  final String sentiment;
  final double confidence;

  AnalysisResult({
    required this.riskScore,
    required this.sentiment,
    required this.confidence,
  });
}

class AlertItem {
  final SocialPost post;
  final AnalysisResult result;
  final DateTime timestamp;

  AlertItem({
    required this.post,
    required this.result,
    required this.timestamp,
  });
}

// State class
class SentimentFeedState {
  final List<SocialPost> liveFeed;
  final List<AlertItem> alertHistory;
  final Map<String, List<SocialPost>> locationClusters;
  final bool isInitialized;

  SentimentFeedState({
    this.liveFeed = const [],
    this.alertHistory = const [],
    this.locationClusters = const {},
    this.isInitialized = false,
  });

  SentimentFeedState copyWith({
    List<SocialPost>? liveFeed,
    List<AlertItem>? alertHistory,
    Map<String, List<SocialPost>>? locationClusters,
    bool? isInitialized,
  }) {
    return SentimentFeedState(
      liveFeed: liveFeed ?? this.liveFeed,
      alertHistory: alertHistory ?? this.alertHistory,
      locationClusters: locationClusters ?? this.locationClusters,
      isInitialized: isInitialized ?? this.isInitialized,
    );
  }
}

// Notifier
class SentimentFeedCubit extends Cubit<SentimentFeedState> {
  SentimentFeedCubit() : super(SentimentFeedState());
  Timer? _feedTimer;

  static const List<String> _uaeUsernames = [
    'ahmed_dubai',
    'fatima_abudhabi',
    'mohammed_sharjah',
    'sara_uae',
    'khalid_marina',
    'noura_ajman',
    'omar_alain',
    'layla_jbr',
    'rashid_downtown',
    'maryam_dxb',
    'abdullah_uae',
    'hessa_dubai',
    'salem_sharjah',
    'aisha_abudhabi',
    'hamdan_emirates',
  ];

  static const List<String> _socialSources = [
    'Twitter',
    'Facebook',
    'Threads',
    'Instagram',
  ];

  static final List<Map<String, dynamic>> _mockPosts = [
    {
      "text": "Anyone else stuck on E311 near City Centre Ajman? Water is almost level with the car hoods. ⛈️ Be careful everyone! #UAErain #DubaiFlood",
      "location": "Ajman",
      "mediaUrl": "https://pub-41197c0bd6324fee9cdadfb6c87b2768.r2.dev/1767258068587_ahjv3b_flashflood_real.jpeg",
      "mediaType": "image",
      "isAI": false,
    },
    {
      "text": "Visibility is basically ZERO on the road to Al Ain. If you don't have to drive, DON'T. It's scary out there. 😷🌪️ #UAEPurpleAlert",
      "location": "Al Ain",
      "mediaUrl": "https://pub-41197c0bd6324fee9cdadfb6c87b2768.r2.dev/1767275433434_17z4pc_Sandstorm_Real.png",
      "mediaType": "image",
      "isAI": false,
    },
    {
      "text": "URGENT: Fire at residential building in Dubai Marina! Multiple floors affected. Evacuate immediately if you're nearby! 🔥🚨 #DubaiFire #Emergency",
      "location": "Dubai Marina",
      "mediaUrl": "https://pub-41197c0bd6324fee9cdadfb6c87b2768.r2.dev/1767258749446_adjkul_Twitter_Video_Download.mp4",
      "mediaType": "video",
      "isAI": false,
    },
    {
      "text": "Flash flooding in Sharjah! Roads completely submerged. Stay home if possible! 🌊💦 #SharjahFlood #UAEWeather",
      "location": "Sharjah",
      "mediaUrl": "https://pub-41197c0bd6324fee9cdadfb6c87b2768.r2.dev/1767257740728_kcmk2r_Gemini_Generated_Image__14_.png",
      "mediaType": "image",
      "isAI": true,
    },
    {
      "text": "Massive sandstorm approaching from the west! Visibility dropping fast. Take shelter now! 🌪️⚠️ #Sandstorm #UAEAlert",
      "location": "Abu Dhabi",
      "mediaUrl": "https://pub-41197c0bd6324fee9cdadfb6c87b2768.r2.dev/1767257851627_7e5u90_Gemini_Generated_Image__15_.jpg",
      "mediaType": "image",
      "isAI": true,
    },
    {
      "text": "High-rise fire in Downtown Dubai! Emergency services on scene. Avoid the area! 🔥🚒 #DubaiEmergency",
      "location": "Downtown Dubai",
      "mediaUrl": "https://pub-41197c0bd6324fee9cdadfb6c87b2768.r2.dev/1767257953120_fe4gje_Gemini_Generated_Image__16_.png",
      "mediaType": "image",
      "isAI": true,
    },
    {
      "text": "Condo fire spreading rapidly! Residents evacuating. Pray for everyone's safety 🙏🔥 #FireEmergency #UAE",
      "location": "Dubai",
      "mediaUrl": "https://pub-41197c0bd6324fee9cdadfb6c87b2768.r2.dev/1767258702326_u61zh5_Burning_Condo_Escape_POV.mp4",
      "mediaType": "video",
      "isAI": true,
    },
    {
      "text": "Beautiful sunset today! 🌅 #DubaiLife",
      "location": "Beach Area",
      "mediaUrl": null,
      "mediaType": null,
      "isAI": false,
    },
    {
      "text": "Traffic is heavy on Sheikh Zayed Road as usual 🚗 #DubaiTraffic",
      "location": "Sheikh Zayed Road",
      "mediaUrl": null,
      "mediaType": null,
      "isAI": false,
    },
    {
      "text": "Great coffee at the new cafe in JBR ☕ #DubaiCoffee",
      "location": "JBR",
      "mediaUrl": null,
      "mediaType": null,
      "isAI": false,
    },
    {
      "text": "Another flood warning for low-lying areas! Water rising fast near Dubai Creek. Stay alert! 🌊⚠️ #DubaiFlood",
      "location": "Dubai Creek",
      "mediaUrl": "https://pub-41197c0bd6324fee9cdadfb6c87b2768.r2.dev/1767258068587_ahjv3b_flashflood_real.jpeg",
      "mediaType": "image",
      "isAI": false,
    },
    {
      "text": "Fire trucks everywhere in Business Bay! Smoke visible from kilometers away 🔥🚨 #DubaiFire",
      "location": "Business Bay",
      "mediaUrl": "https://pub-41197c0bd6324fee9cdadfb6c87b2768.r2.dev/1767258117660_70m2lf_fire_condo_real.jpg",
      "mediaType": "image",
      "isAI": false,
    },
  ];

  void initialize() {
    if (state.isInitialized) return;

    // Add initial posts
    final initialPosts = <SocialPost>[];
    final initialPostCount = 3 + Random().nextInt(3);
    
    for (int i = 0; i < initialPostCount; i++) {
      final randomPostData = _mockPosts[Random().nextInt(_mockPosts.length)];
      final post = SocialPost(
        id: '${DateTime.now().millisecondsSinceEpoch}_$i',
        text: randomPostData['text'] as String,
        timestamp: DateTime.now().subtract(Duration(minutes: i * 2)),
        username: _uaeUsernames[Random().nextInt(_uaeUsernames.length)],
        location: randomPostData['location'] as String,
        mediaUrl: randomPostData['mediaUrl'] as String?,
        mediaType: randomPostData['mediaType'] as String?,
        isAI: randomPostData['isAI'] as bool,
        source: _socialSources[Random().nextInt(_socialSources.length)],
      );
      initialPosts.add(post);
    }

    emit(state.copyWith(
      liveFeed: initialPosts,
      isInitialized: true,
    ));

    // Start feed timer
    startFeedTimer();
  }

  void startFeedTimer() {
    _feedTimer?.cancel();
    _feedTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (state.liveFeed.length < 50) {
        addNewPost();
      }
    });
  }

  void addNewPost() {
    final randomPostData = _mockPosts[Random().nextInt(_mockPosts.length)];
    final post = SocialPost(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: randomPostData['text'] as String,
      timestamp: DateTime.now(),
      username: _uaeUsernames[Random().nextInt(_uaeUsernames.length)],
      location: randomPostData['location'] as String,
      mediaUrl: randomPostData['mediaUrl'] as String?,
      mediaType: randomPostData['mediaType'] as String?,
      isAI: randomPostData['isAI'] as bool,
      source: _socialSources[Random().nextInt(_socialSources.length)],
    );

    emit(state.copyWith(
      liveFeed: [post, ...state.liveFeed],
    ));
  }

  void updatePost(SocialPost updatedPost) {
    final updatedFeed = state.liveFeed.map((post) {
      return post.id == updatedPost.id ? updatedPost : post;
    }).toList();

    emit(state.copyWith(liveFeed: updatedFeed));
  }

  void addAlert(AlertItem alert) {
    final updatedAlerts = [alert, ...state.alertHistory];
    if (updatedAlerts.length > 10) {
      updatedAlerts.removeLast();
    }

    emit(state.copyWith(alertHistory: updatedAlerts));
  }

  void updateLocationCluster(String key, List<SocialPost> posts) {
    final updatedClusters = Map<String, List<SocialPost>>.from(state.locationClusters);
    updatedClusters[key] = posts;
    emit(state.copyWith(locationClusters: updatedClusters));
  }

  void removeLocationCluster(String key) {
    final updatedClusters = Map<String, List<SocialPost>>.from(state.locationClusters);
    updatedClusters.remove(key);
    emit(state.copyWith(locationClusters: updatedClusters));
  }

  @override
  Future<void> close() {
    _feedTimer?.cancel();
    return super.close();
  }
}
