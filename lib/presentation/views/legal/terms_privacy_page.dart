import 'package:flutter/material.dart';

/// Static Terms of Service & Privacy Policy shown from the create-account
/// screen. Content is intentionally self-contained (no network) so it is always
/// available, including offline.
class TermsPrivacyPage extends StatelessWidget {
  const TermsPrivacyPage({super.key});

  static const _lastUpdated = 'Last updated: 17 September 2026';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Terms & Privacy Policy'),
        leading: GestureDetector(
          child: Icon(Icons.chevron_left),
          onTap: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text(
            'Vanguard Disaster Response',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _lastUpdated,
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),

          _Section(
            title: '1. Acceptance of Terms',
            body:
                'By creating an account and using the Vanguard mobile app '
                '("the App"), you agree to these Terms of Service and the '
                'Privacy Policy below. If you do not agree, please do not use '
                'the App.',
          ),
          _Section(
            title: '2. Purpose of the App',
            body:
                'Vanguard helps communities prepare for and respond to '
                'disasters — sharing incident reports, hazard alerts, '
                'evacuation guidance, and emergency contacts. It is a support '
                'tool and is not a substitute for official emergency services. '
                'In a life-threatening emergency, always call your local '
                'emergency number (999 in Malaysia) first.',
          ),
          _Section(
            title: '3. Emergency & Safety Disclaimer',
            body:
                'Incident data, maps, routing and AI guidance are provided on '
                'a best-effort basis and may be delayed, incomplete or '
                'inaccurate. Evacuation routes and shelter information depend '
                'on third-party and open data sources and current conditions '
                'may differ. You are responsible for exercising your own '
                'judgement and following instructions from official '
                'authorities.',
          ),
          _Section(
            title: '4. Your Account',
            body:
                'You are responsible for keeping your login credentials '
                'secure and for all activity under your account. Provide '
                'accurate information and keep it up to date so responders can '
                'reach you in an emergency.',
          ),
          _Section(
            title: '5. Acceptable Use',
            body:
                'Do not submit false or misleading reports, misuse SOS or '
                'panic features, harass other users, or attempt to disrupt the '
                'service. Abuse of emergency features may lead to account '
                'suspension and may be reported to authorities.',
          ),

          const Divider(height: 40),

          Text(
            'Privacy Policy',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),

          _Section(
            title: '6. Information We Collect',
            body:
                'We collect the account details you provide (such as name, '
                'email and phone), and — with your permission — your device '
                'location to show nearby incidents, shelters and routes. '
                'Medical information you enter (blood type, allergies, notes) '
                'is stored locally on your device and is only shared when you '
                'choose to (for example, by showing your emergency QR code).',
          ),
          _Section(
            title: '7. How We Use Your Information',
            body:
                'Your information is used to operate core features: alerting '
                'your emergency contacts, matching you with responders, '
                'showing relevant incidents and evacuation guidance, and '
                'improving safety features. Location is used only while the '
                'relevant feature is active.',
          ),
          _Section(
            title: '8. Sharing',
            body:
                'We share information only as needed to deliver the service '
                '(for example, sending an SOS with your location to the '
                'contacts you have chosen). We do not sell your personal data. '
                'Some features rely on open, third-party services (maps, '
                'geocoding and routing) which receive only the data required '
                'to fulfil a request.',
          ),
          _Section(
            title: '9. Your Choices',
            body:
                'You can review and edit your profile and medical information '
                'at any time, revoke location permission in your device '
                'settings, and request account deletion. Disabling certain '
                'permissions may limit safety features.',
          ),
          _Section(
            title: '10. Contact',
            body:
                'For questions about these terms or your data, contact us '
                'through the in-app Feedback & Support screen.',
          ),

          const SizedBox(height: 8),
          Text(
            'This is a summary policy provided within the app for transparency '
            'and may be updated from time to time.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }
}
