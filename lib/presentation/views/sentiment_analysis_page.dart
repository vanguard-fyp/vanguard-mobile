import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:video_player/video_player.dart';
import 'package:vanguard_mobile/domain/sentiment/sentiment_provider.dart';

class SentimentAnalysisPage extends StatefulWidget {
  const SentimentAnalysisPage({super.key});

  @override
  State<SentimentAnalysisPage> createState() => _SentimentAnalysisPageState();
}

class _SentimentAnalysisPageState extends State<SentimentAnalysisPage>
    with TickerProviderStateMixin {
  SocialPost? _currentProcessing;
  Timer? _typewriterTimer;
  int _typewriterIndex = 0;
  bool _isProcessing = false;

  late AnimationController _pulseController;
  late AnimationController _alertController;

  // Local notifications
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  // Threshold for triggering analysis
  static const int _clusterThreshold = 3;

  // UAE resident usernames

  // Social media sources


  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();

    _alertController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    // Initialize local notifications
    _initializeNotifications();

    // Initialize provider (will add posts and start timer)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<SentimentFeedCubit>().initialize();

      // Process initial posts
      final initialPosts = context.read<SentimentFeedCubit>().state.liveFeed;
      for (var post in initialPosts) {
        _checkAndProcessCluster(post);
      }

      // Listen for new posts and process them
      context.read<SentimentFeedCubit>().stream.listen((next) {
        if (next.liveFeed.isNotEmpty) {
          // New post added - check if it needs processing
          final newPost = next.liveFeed.first;
          _checkAndProcessCluster(newPost);
        }
      });
    });
  }

  Future<void> _initializeNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        // Handle notification tap
      },
    );

    // Request notification permissions for Android 13+
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (androidPlugin != null) {
      await androidPlugin.requestNotificationsPermission();

      // Create notification channel for Android
      const androidChannel = AndroidNotificationChannel(
        'emergency_alerts',
        'Emergency Alerts',
        description: 'Notifications for emergency disaster alerts',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      );

      await androidPlugin.createNotificationChannel(androidChannel);
    }
  }


  @override
  void dispose() {
    _typewriterTimer?.cancel();
    _pulseController.dispose();
    _alertController.dispose();
    super.dispose();
  }


  void _checkAndProcessCluster(SocialPost post) {
    // Skip AI-generated content from analysis
    if (post.isAI) return;

    // Get keywords from the post
    final keywords = _extractKeywords(post.text);

    if (keywords.isEmpty) return;

    // Create a cluster key based on location and keywords
    final clusterKey = '${post.location}_${keywords.join('_')}';

    // Get current clusters from provider
    final currentClusters = context
        .read<SentimentFeedCubit>()
        .state
        .locationClusters;
    final clusterPosts = List<SocialPost>.from(
      currentClusters[clusterKey] ?? [],
    );

    // Add post to cluster
    clusterPosts.add(post);
    context.read<SentimentFeedCubit>().updateLocationCluster(
      clusterKey,
      clusterPosts,
    );

    // Check if cluster threshold is reached
    if (clusterPosts.length >= _clusterThreshold) {
      // Mark posts in cluster as pending processing
      for (var clusterPost in clusterPosts) {
        if (!clusterPost.isProcessed) {
          _processPost(clusterPost);
        }
      }

      // Clear the cluster after processing
      context.read<SentimentFeedCubit>().removeLocationCluster(clusterKey);
    }
  }

  List<String> _extractKeywords(String text) {
    final lowerText = text.toLowerCase();
    final keywords = <String>[];

    final keywordMap = {
      'fire': 'fire',
      'flood': 'flood',
      'earthquake': 'earthquake',
      'tremor': 'earthquake',
      'help': 'emergency',
      'trapped': 'emergency',
      'evacuate': 'emergency',
      'collapsed': 'emergency',
    };

    for (final entry in keywordMap.entries) {
      if (lowerText.contains(entry.key)) {
        if (!keywords.contains(entry.value)) {
          keywords.add(entry.value);
        }
      }
    }

    return keywords;
  }

  Future<void> _processPost(SocialPost post) async {
    if (_isProcessing) return;

    setState(() {
      _isProcessing = true;
      _currentProcessing = post;
      _typewriterIndex = 0;
    });

    // Typewriter effect
    _startTypewriter(post.text);

    // Simulate processing delay
    await Future.delayed(const Duration(milliseconds: 2000));

    final result = _analyzePost(post.text);

    setState(() {
      _currentProcessing = _currentProcessing?.copyWith(
        riskScore: result.riskScore,
        sentiment: result.sentiment,
        confidence: result.confidence,
        isProcessed: true,
      );

      // Update the post in the provider
      final updatedPost = post.copyWith(
        riskScore: result.riskScore,
        sentiment: result.sentiment,
        confidence: result.confidence,
        isProcessed: true,
      );
      context.read<SentimentFeedCubit>().updatePost(updatedPost);
    });

    await Future.delayed(const Duration(milliseconds: 1000));

    if (result.riskScore > 0.7) {
      _alertController.forward(from: 0);

      // Schedule notification to be sent after 2 minutes
      Future.delayed(const Duration(minutes: 2), () {
        _showLocalNotification(post, result);
      });

      // Add alert to provider
      context.read<SentimentFeedCubit>().addAlert(
        AlertItem(post: post, result: result, timestamp: DateTime.now()),
      );
    }

    setState(() {
      _isProcessing = false;
      _currentProcessing = null;
    });
  }

  void _startTypewriter(String text) {
    _typewriterTimer?.cancel();
    _typewriterTimer = Timer.periodic(const Duration(milliseconds: 30), (
      timer,
    ) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_typewriterIndex < text.length) {
        setState(() {
          _typewriterIndex++;
        });
      } else {
        timer.cancel();
      }
    });
  }

  AnalysisResult _analyzePost(String text) {
    final lowerText = text.toLowerCase();
    double riskScore = 0.0;

    // Keyword detection
    final keywords = {
      'fire': 0.9,
      'flood': 0.85,
      'earthquake': 0.95,
      'help': 0.7,
      'trapped': 0.9,
      'evacuate': 0.85,
      'collapsed': 0.9,
      'emergency': 0.8,
      'disaster': 0.85,
    };

    for (final entry in keywords.entries) {
      if (lowerText.contains(entry.key)) {
        riskScore = max(riskScore, entry.value);
      }
    }

    // Calculate confidence based on risk score
    double confidence;
    if (riskScore > 0.7) {
      confidence = 0.85 + Random().nextDouble() * 0.14;
    } else if (riskScore > 0.4) {
      confidence = 0.70 + Random().nextDouble() * 0.15;
    } else {
      confidence = 0.60 + Random().nextDouble() * 0.20;
    }

    return AnalysisResult(
      riskScore: riskScore,
      sentiment: '',
      confidence: confidence,
    );
  }

  Future<void> _showLocalNotification(
    SocialPost post,
    AnalysisResult result,
  ) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        'emergency_alerts',
        'Emergency Alerts',
        channelDescription: 'Notifications for emergency disaster alerts',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
        icon: '@mipmap/ic_launcher',
        color: Color(0xFFEF4444),
      );

      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _localNotifications.show(
        id: DateTime.now().millisecond,
        title: '🚨 HIGH RISK ALERT DETECTED',
        body:
            '${post.location}: ${post.text.substring(0, post.text.length > 100 ? 100 : post.text.length)}...',
        notificationDetails: notificationDetails,
      );
    } catch (e) {
      // Notification failed - silently ignore (background notification)
    }
  }

  // Manual test notification for demo purposes
  Future<void> _sendTestNotification() async {
    try {
      const androidDetails = AndroidNotificationDetails(
        'emergency_alerts',
        'Emergency Alerts',
        channelDescription: 'Notifications for emergency disaster alerts',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
        icon: '@mipmap/ic_launcher',
        color: Color(0xFFEF4444),
        playSound: true,
        enableVibration: true,
      );

      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _localNotifications.show(
        id: DateTime.now().millisecond,
        title: '🚨 HIGH RISK ALERT DETECTED',
        body:
            'Dubai Marina: URGENT: Fire at residential building! Multiple floors affected. Evacuate immediately if you\'re nearby! 🔥🚨',
        notificationDetails: notificationDetails,
        payload: 'emergency_alert',
      );
    } catch (e) {
      // Notification failed - show SnackBar as fallback
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🚨 EMERGENCY: Fire at Dubai Marina! Check alerts.'),
            backgroundColor: Color(0xFFEF4444),
            duration: Duration(seconds: 5),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'AI Sentiment Analysis',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _buildLiveFeed(),
    );
  }

  Widget _buildLiveFeed() {
    final feedState = context.watch<SentimentFeedCubit>().state;
    final liveFeed = feedState.liveFeed;

    return Container(
      decoration: BoxDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withValues(alpha: 0.3),
                        blurRadius: 8,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'LIVE FEED',
                  style: TextStyle(
                    color: Color(0xFF10B981),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    // Manual trigger for demo - send notification after 5 seconds silently
                    Future.delayed(const Duration(seconds: 5), () {
                      _sendTestNotification();
                    });
                  },
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_on,
                        size: 10,
                        color: Color(0xFF9CA3AF),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Dubai, UAE',
                        style: TextStyle(
                          color: Color(0xFF9CA3AF),
                          fontSize: 11,
                          fontWeight: FontWeight.w300,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  '${liveFeed.length} posts',
                  style: const TextStyle(
                    color: Color(0xFF6B7280),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: liveFeed.isEmpty
                ? const Center(
                    child: Text(
                      'Waiting for posts...',
                      style: TextStyle(color: Color(0xFF6B7280)),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: liveFeed.length,
                    itemBuilder: (context, index) {
                      final post = liveFeed[index];
                      return _buildPostCard(post);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostCard(SocialPost post) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF4B5563) : const Color(0xFFE5E7EB),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFF3B82F6),
                child: Text(
                  post.username[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '@${post.username}',
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFFE5E7EB)
                                : const Color(0xFF374151),
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.circle,
                          size: 3,
                          color: isDark
                              ? const Color(0xFF6B7280)
                              : const Color(0xFF9CA3AF),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatTime(post.timestamp),
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF9CA3AF)
                                : const Color(0xFF9CA3AF),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on,
                          size: 12,
                          color: isDark
                              ? const Color(0xFF9CA3AF)
                              : const Color(0xFF6B7280),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          post.location,
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF9CA3AF)
                                : const Color(0xFF6B7280),
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.circle,
                          size: 3,
                          color: isDark
                              ? const Color(0xFF6B7280)
                              : const Color(0xFF9CA3AF),
                        ),
                        const SizedBox(width: 6),
                        _getSourceIcon(post.source),
                        const SizedBox(width: 3),
                        Text(
                          post.source,
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF9CA3AF)
                                : const Color(0xFF6B7280),
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (post.isAI)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.purple.shade100,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.purple.shade300),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        size: 10,
                        color: Colors.purple.shade700,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'AI',
                        style: TextStyle(
                          color: Colors.purple.shade700,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            post.text,
            style: TextStyle(
              color: isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1F2937),
              fontSize: 14,
              height: 1.4,
            ),
          ),
          if (post.mediaUrl != null) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => _showMediaFullScreen(
                context,
                post.mediaUrl!,
                post.mediaType!,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: post.mediaType == 'video'
                    ? Container(
                        height: 180,
                        color: Colors.black,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Image.network(
                              post.mediaUrl!,
                              width: double.infinity,
                              height: 180,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return Container(
                                  color: Colors.grey.shade300,
                                  child: const Center(
                                    child: Icon(
                                      Icons.videocam,
                                      size: 40,
                                      color: Colors.grey,
                                    ),
                                  ),
                                );
                              },
                            ),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.4),
                                shape: BoxShape.circle,
                              ),
                              padding: const EdgeInsets.all(10),
                              child: const Icon(
                                Icons.play_arrow,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                          ],
                        ),
                      )
                    : Image.network(
                        post.mediaUrl!,
                        width: double.infinity,
                        height: 180,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            height: 180,
                            color: Colors.grey.shade200,
                            child: Center(
                              child: CircularProgressIndicator(
                                value:
                                    loadingProgress.expectedTotalBytes != null
                                    ? loadingProgress.cumulativeBytesLoaded /
                                          loadingProgress.expectedTotalBytes!
                                    : null,
                              ),
                            ),
                          );
                        },
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            height: 180,
                            color: Colors.grey.shade300,
                            child: const Center(
                              child: Icon(
                                Icons.broken_image,
                                size: 40,
                                color: Colors.grey,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
          if (post.riskScore != null) ...[
            const SizedBox(height: 12),
            Text(
              'Risk: ${(post.riskScore! * 100).toInt()}%',
              style: TextStyle(
                color: _getRiskColor(post.riskScore!),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ] else if (post.isAI) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: Colors.purple.shade600,
                ),
                const SizedBox(width: 4),
                Text(
                  'AI-generated content',
                  style: TextStyle(
                    color: Colors.purple.shade600,
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }




  Color _getRiskColor(double risk) {
    if (risk > 0.7) return Colors.red.shade400;
    if (risk > 0.4) return Colors.orange.shade400;
    return Colors.green.shade400;
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);

    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    return '${diff.inHours}h ago';
  }

  Widget _getSourceIcon(String source) {
    IconData icon;
    Color color;

    switch (source) {
      case 'Twitter':
        icon = Icons.tag; // X/Twitter icon
        color = const Color(0xFF1DA1F2);
        break;
      case 'Facebook':
        icon = Icons.facebook;
        color = const Color(0xFF1877F2);
        break;
      case 'Threads':
        icon = Icons.alternate_email;
        color = const Color(0xFF000000);
        break;
      case 'Instagram':
        icon = Icons.camera_alt;
        color = const Color(0xFFE4405F);
        break;
      default:
        icon = Icons.public;
        color = const Color(0xFF6B7280);
    }

    return Icon(icon, size: 12, color: color);
  }

  void _showMediaFullScreen(
    BuildContext context,
    String mediaUrl,
    String mediaType,
  ) {
    if (mediaType == 'video') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => VideoPlayerScreen(videoUrl: mediaUrl),
        ),
      );
    } else {
      showDialog(
        context: context,
        barrierColor: Colors.black87,
        builder: (context) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(10),
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: Image.network(
                    mediaUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Center(
                        child: Icon(
                          Icons.broken_image,
                          size: 80,
                          color: Colors.white,
                        ),
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 30),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }
}

// Video Player Screen
class VideoPlayerScreen extends StatefulWidget {
  final String videoUrl;

  const VideoPlayerScreen({super.key, required this.videoUrl});

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  late VideoPlayerController _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
      ..initialize().then((_) {
        setState(() {
          _isInitialized = true;
        });
        _controller.play();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.9),
      body: Center(
        child: Stack(
          children: [
            Center(
              child: _isInitialized
                  ? ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: screenWidth * 0.8,
                        maxHeight: screenHeight * 0.8,
                      ),
                      child: AspectRatio(
                        aspectRatio: _controller.value.aspectRatio,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            VideoPlayer(_controller),
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  _controller.value.isPlaying
                                      ? _controller.pause()
                                      : _controller.play();
                                });
                              },
                              child: Container(
                                color: Colors.transparent,
                                child: Center(
                                  child: AnimatedOpacity(
                                    opacity: _controller.value.isPlaying
                                        ? 0.0
                                        : 1.0,
                                    duration: const Duration(milliseconds: 300),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.5),
                                        shape: BoxShape.circle,
                                      ),
                                      padding: const EdgeInsets.all(20),
                                      child: const Icon(
                                        Icons.play_arrow,
                                        color: Colors.white,
                                        size: 60,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const CircularProgressIndicator(color: Colors.white),
            ),
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              right: 10,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 30),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
