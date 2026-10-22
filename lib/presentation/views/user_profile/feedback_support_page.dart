import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';

class FeedbackSupportPage extends StatefulWidget {
  const FeedbackSupportPage({super.key});

  @override
  State<FeedbackSupportPage> createState() => _FeedbackSupportPageState();
}

class _FeedbackSupportPageState extends State<FeedbackSupportPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Form State
  final _formKey = GlobalKey<FormState>();
  final _subjectController = TextEditingController();
  final _messageController = TextEditingController();
  final _emailController = TextEditingController();

  String _selectedCategory = 'Bug Report';
  int _rating = 5;
  bool _isSubmitting = false;
  String? _submittedTicketId;

  final List<String> _quickTags = [
    'App Crash',
    'Map Display',
    'AI Assistant',
    'GPS Accuracy',
    'Alert Delay',
    'UI Design',
    'Feature Request',
  ];
  final Set<String> _selectedQuickTags = {};

  final List<Map<String, dynamic>> _faqs = [
    {
      'id': 1,
      'q': 'How do I submit an emergency incident report?',
      'a': 'Tap the "Incidents" tab and select "+ Report Hazard". You can submit simple text descriptions or attach photos and videos. Your location will be automatically detected or can be typed with instant suggestions.',
      'category': 'Incidents',
      'isPopular': true,
      'helpfulCount': 48,
    },
    {
      'id': 2,
      'q': 'How does the AI Emergency Voice Call Assist work?',
      'a': 'Tap the "AI Assist" button on the Home screen to connect to a real-time hands-free voice call. The AI provides step-by-step survival protocols, evacuation routes, and CPR instructions.',
      'category': 'AI Assist',
      'isPopular': true,
      'helpfulCount': 72,
    },
    {
      'id': 3,
      'q': 'What happens when I trigger the SOS button?',
      'a': 'Holding the SOS button sends an instant high-priority distress beacon with your live GPS coordinates to your registered emergency contacts and regional command authorities.',
      'category': 'SOS Alert',
      'isPopular': true,
      'helpfulCount': 95,
    },
    {
      'id': 4,
      'q': 'How are local and global disaster alerts verified?',
      'a': 'Global alerts synchronize continuously with GDACS (Global Disaster Alert and Coordination System). Local citizen reports are verified with automated cross-referencing and official NADMA feeds.',
      'category': 'Incidents',
      'isPopular': false,
      'helpfulCount': 35,
    },
    {
      'id': 5,
      'q': 'Can I use the application when offline or low-bandwidth?',
      'a': 'Yes! Emergency guidelines, safety checklists, and offline hotline numbers are stored locally on your device for immediate access without an active internet connection.',
      'category': 'General',
      'isPopular': false,
      'helpfulCount': 54,
    },
    {
      'id': 6,
      'q': 'How do I update my medical information and emergency contacts?',
      'a': 'Go to Profile > Emergency Contact to manage your trusted contacts, or use the Emergency Contacts & Medical Info section directly on the Home page.',
      'category': 'General',
      'isPopular': false,
      'helpfulCount': 41,
    },
  ];

  String _faqQuery = '';
  String _selectedFaqCategory = 'All';
  final Set<int> _helpfulFaqs = {};

  final List<String> _faqCategories = [
    'All',
    'Incidents',
    'AI Assist',
    'SOS Alert',
    'General',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final user = context.read<AuthCubit>().state.user;
    _emailController.text = user?.email ?? '';
  }

  @override
  void dispose() {
    _tabController.dispose();
    _subjectController.dispose();
    _messageController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submitFeedback() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;

    final randomId = 10000 + Random().nextInt(89999);
    setState(() {
      _isSubmitting = false;
      _submittedTicketId = 'VAN-$randomId';
    });

    HapticFeedback.heavyImpact();
  }

  void _resetForm() {
    setState(() {
      _submittedTicketId = null;
      _subjectController.clear();
      _messageController.clear();
      _selectedCategory = 'Bug Report';
      _rating = 5;
      _selectedQuickTags.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Feedback & Support',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
        ),
        elevation: 0,
        leading: GestureDetector(
          child: Icon(Icons.chevron_left),
          onTap: () => Navigator.pop(context),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            height: 40,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(20),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              indicator: BoxDecoration(
                color: primary,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              labelColor: Colors.white,
              unselectedLabelColor: isDark
                  ? const Color(0xFF94A3B8)
                  : const Color(0xFF64748B),
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              tabs: const [
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.edit_note_rounded, size: 18),
                      SizedBox(width: 8),
                      Text('Send Feedback'),
                    ],
                  ),
                ),
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.help_outline_rounded, size: 18),
                      SizedBox(width: 8),
                      Text('Help & FAQs'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildFeedbackTab(isDark, primary),
          _buildFaqTab(isDark, primary),
        ],
      ),
    );
  }

  // ─── 1. FEEDBACK TAB ────────────────────────────────────────────────────────
  Widget _buildFeedbackTab(bool isDark, Color primary) {
    if (_submittedTicketId != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF10B981),
                  size: 52,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Feedback Received!',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'Your ticket reference is #$_submittedTicketId.\nOur technical team will review your report to continuously improve public safety.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: _resetForm,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Submit Another Inquiry'),
              ),
            ],
          ),
        ),
      );
    }

    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark
        ? Colors.white12
        : Colors.black.withValues(alpha: 0.08);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                      : [const Color(0xFFEFF6FF), const Color(0xFFDBEAFE)],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: primary.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.volunteer_activism_rounded,
                      color: primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'We Value Your Input',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Report issues or share your emergency response feedback.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF475569),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Category Chips
            const Text(
              'Feedback Category',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  [
                    'Bug Report',
                    'Feature Idea',
                    'Emergency Response',
                    'App Usability',
                    'General',
                  ].map((cat) {
                    final isSelected = _selectedCategory == cat;
                    return ChoiceChip(
                      label: Text(cat),
                      selected: isSelected,
                      onSelected: (val) {
                        if (val) setState(() => _selectedCategory = cat);
                      },
                      selectedColor: primary.withValues(alpha: 0.18),
                      backgroundColor: cardBg,
                      labelStyle: TextStyle(
                        color: isSelected
                            ? primary
                            : (isDark ? Colors.white70 : Colors.black87),
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontSize: 12.5,
                      ),
                      side: BorderSide(
                        color: isSelected ? primary : borderColor,
                      ),
                    );
                  }).toList(),
            ),
            const SizedBox(height: 20),

            // Rating Stars
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Overall App Satisfaction',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: List.generate(5, (index) {
                      final star = index + 1;
                      final isFilled = star <= _rating;
                      return IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setState(() => _rating = star);
                        },
                        icon: Icon(
                          isFilled
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: isFilled
                              ? const Color(0xFFF59E0B)
                              : (isDark ? Colors.white30 : Colors.black26),
                          size: 34,
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _ratingDescription(_rating),
                    style: TextStyle(
                      color: primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Quick Topic Tags
            const Text(
              'Related Features (Optional)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _quickTags.map((tag) {
                final isSelected = _selectedQuickTags.contains(tag);
                return FilterChip(
                  label: Text(tag),
                  selected: isSelected,
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _selectedQuickTags.add(tag);
                      } else {
                        _selectedQuickTags.remove(tag);
                      }
                    });
                  },
                  selectedColor: primary.withValues(alpha: 0.15),
                  backgroundColor: cardBg,
                  labelStyle: TextStyle(
                    color: isSelected
                        ? primary
                        : (isDark ? Colors.white60 : Colors.black54),
                    fontSize: 12,
                  ),
                  side: BorderSide(color: isSelected ? primary : borderColor),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Title Field
            TextFormField(
              controller: _subjectController,
              style: TextStyle(color: isDark ? Colors.white : Colors.black),
              decoration: InputDecoration(
                labelText: 'Subject *',
                hintText: 'e.g. Map markers loading slowly in flood mode',
                filled: true,
                fillColor: cardBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: borderColor),
                ),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Please provide a subject'
                  : null,
            ),
            const SizedBox(height: 14),

            // Message Field
            TextFormField(
              controller: _messageController,
              maxLines: 5,
              maxLength: 1000,
              style: TextStyle(color: isDark ? Colors.white : Colors.black),
              decoration: InputDecoration(
                labelText: 'Detailed Description *',
                hintText: 'Describe the issue, device model, or feature recommendation…',
                alignLabelWithHint: true,
                filled: true,
                fillColor: cardBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: borderColor),
                ),
              ),
              validator: (v) => (v == null || v.trim().length < 5)
                  ? 'Please enter at least 5 characters'
                  : null,
            ),
            const SizedBox(height: 14),

            // Contact Email
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              style: TextStyle(color: isDark ? Colors.white : Colors.black),
              decoration: InputDecoration(
                labelText: 'Contact Email (Optional)',
                hintText: 'For resolution updates',
                prefixIcon: const Icon(Icons.email_outlined, size: 20),
                filled: true,
                fillColor: cardBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: borderColor),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Submit Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: _isSubmitting ? null : _submitFeedback,
                style: FilledButton.styleFrom(
                  backgroundColor: primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.send_rounded, size: 18),
                          SizedBox(width: 8),
                          Text(
                            'Submit Feedback',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _ratingDescription(int rating) {
    switch (rating) {
      case 5:
        return '⭐⭐⭐⭐⭐ Highly Satisfied (Excellent & Reliable)';
      case 4:
        return '⭐⭐⭐⭐ Very Good (Smooth Experience)';
      case 3:
        return '⭐⭐⭐ Satisfactory (Acceptable)';
      case 2:
        return '⭐⭐ Needs Improvement';
      case 1:
        return '⭐ Critical Issues Encountered';
      default:
        return '';
    }
  }

  // ─── 2. FAQS TAB ───────────────────────────────────────────────────────────
  Widget _buildFaqTab(bool isDark, Color primary) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark
        ? Colors.white12
        : Colors.black.withValues(alpha: 0.08);

    final filteredFaqs = _faqs.where((faq) {
      final matchesCat =
          _selectedFaqCategory == 'All' ||
          (faq['category'] as String) == _selectedFaqCategory;
      if (!matchesCat) return false;

      if (_faqQuery.trim().isEmpty) return true;
      final q = _faqQuery.toLowerCase();
      return (faq['q'] as String).toLowerCase().contains(q) ||
          (faq['a'] as String).toLowerCase().contains(q);
    }).toList();

    final popularFaqs = _faqs.where((f) => f['isPopular'] == true).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // Search Input
        TextField(
          onChanged: (v) => setState(() => _faqQuery = v),
          style: TextStyle(color: isDark ? Colors.white : Colors.black),
          decoration: InputDecoration(
            hintText: 'Search disaster guides & FAQs…',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _faqQuery.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _faqQuery = ''),
                  ),
            filled: true,
            fillColor: cardBg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: borderColor),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Pinned Common Questions Section (when not searching)
        if (_faqQuery.isEmpty && _selectedFaqCategory == 'All') ...[
          Row(
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                color: Color(0xFFEF4444),
                size: 20,
              ),
              const SizedBox(width: 6),
              const Text(
                'Most Common Questions',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final faq in popularFaqs)
            _buildAlignedFaqTile(faq, isDark, primary, cardBg, borderColor),
          const SizedBox(height: 14),
        ],

        // Category Filter Chips
        Row(
          children: [
            const Icon(Icons.filter_list_rounded, size: 18),
            const SizedBox(width: 6),
            const Text(
              'Browse by Topic',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _faqCategories.map((cat) {
              final isSelected = _selectedFaqCategory == cat;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(cat),
                  selected: isSelected,
                  onSelected: (val) {
                    if (val) setState(() => _selectedFaqCategory = cat);
                  },
                  selectedColor: primary.withValues(alpha: 0.18),
                  backgroundColor: cardBg,
                  labelStyle: TextStyle(
                    color: isSelected
                        ? primary
                        : (isDark ? Colors.white70 : Colors.black87),
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 12.5,
                  ),
                  side: BorderSide(color: isSelected ? primary : borderColor),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),

        // Filtered FAQ items
        if (filteredFaqs.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.search_off_rounded,
                    size: 44,
                    color: isDark ? Colors.white30 : Colors.black26,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No matching questions found',
                    style: TextStyle(
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (final faq in filteredFaqs)
            _buildAlignedFaqTile(faq, isDark, primary, cardBg, borderColor),
      ],
    );
  }

  Widget _buildAlignedFaqTile(
    Map<String, dynamic> item,
    bool isDark,
    Color primary,
    Color cardBg,
    Color borderColor,
  ) {
    final id = item['id'] as int;
    final isMarkedHelpful = _helpfulFaqs.contains(id);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          iconColor: primary,
          collapsedIconColor: isDark ? Colors.white60 : Colors.black54,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item['q'] as String,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  item['category'] as String,
                  style: TextStyle(
                    color: primary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['a'] as String,
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF334155),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        'Was this helpful?',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          setState(() {
                            if (isMarkedHelpful) {
                              _helpfulFaqs.remove(id);
                            } else {
                              _helpfulFaqs.add(id);
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isMarkedHelpful
                                ? const Color(0xFF10B981)
                                      .withValues(alpha: 0.15)
                                : (isDark
                                      ? Colors.white10
                                      : Colors.black.withValues(alpha: 0.05)),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.thumb_up_alt_rounded,
                                size: 13,
                                color: isMarkedHelpful
                                    ? const Color(0xFF10B981)
                                    : (isDark
                                          ? Colors.white54
                                          : Colors.black45),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${(item['helpfulCount'] as int) + (isMarkedHelpful ? 1 : 0)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isMarkedHelpful
                                      ? const Color(0xFF10B981)
                                      : (isDark
                                            ? Colors.white54
                                            : Colors.black45),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
