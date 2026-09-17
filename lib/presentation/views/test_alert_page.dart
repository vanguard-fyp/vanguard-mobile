import 'package:flutter/material.dart';
import 'package:vanguard_mobile/data/service/incidents/disaster_alert_service.dart';

class TestAlertPage extends StatefulWidget {
  const TestAlertPage({super.key});

  @override
  State<TestAlertPage> createState() => _TestAlertPageState();
}

class _TestAlertPageState extends State<TestAlertPage> {
  final _alertService = DisasterAlertService();
  final _titleController = TextEditingController();
  final _messageController = TextEditingController();
  
  String _selectedSeverity = 'high';
  String _selectedAlertType = 'earthquake';
  bool _isLoading = false;

  final List<String> _severities = ['low', 'medium', 'high', 'critical'];
  final List<String> _alertTypes = [
    'earthquake',
    'flood',
    'fire',
    'tsunami',
    'hurricane',
    'tornado',
    'landslide',
  ];

  Future<void> _sendTestAlert() async {
    if (_titleController.text.isEmpty || _messageController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields')),
      );
      return;
    }

    setState(() => _isLoading = true);

    final result = await _alertService.sendDisasterAlert(
      title: _titleController.text,
      message: _messageController.text,
      severity: _selectedSeverity,
      alertType: _selectedAlertType,
      latitude: 37.7749, // San Francisco (for testing)
      longitude: -122.4194,
      radiusKm: 50,
    );

    setState(() => _isLoading = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['success']
                ? 'Alert sent successfully!'
                : 'Failed to send alert: ${result['error']}',
          ),
          backgroundColor: result['success'] ? Colors.green : Colors.red,
        ),
      );

      if (result['success']) {
        _titleController.clear();
        _messageController.clear();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Test Disaster Alert'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '⚠️ Test Alert Sender',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'This will send a push notification to all registered devices.',
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Title
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Alert Title',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.title),
              ),
            ),
            const SizedBox(height: 16),

            // Message
            TextField(
              controller: _messageController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Alert Message',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.message),
              ),
            ),
            const SizedBox(height: 16),

            // Severity
            DropdownButtonFormField<String>(
              initialValue: _selectedSeverity,
              decoration: const InputDecoration(
                labelText: 'Severity',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.warning),
              ),
              items: _severities.map((severity) {
                return DropdownMenuItem(
                  value: severity,
                  child: Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 12,
                        color: _getSeverityColor(severity),
                      ),
                      const SizedBox(width: 8),
                      Text(severity.toUpperCase()),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (value) {
                setState(() => _selectedSeverity = value!);
              },
            ),
            const SizedBox(height: 16),

            // Alert Type
            DropdownButtonFormField<String>(
              initialValue: _selectedAlertType,
              decoration: const InputDecoration(
                labelText: 'Alert Type',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.category),
              ),
              items: _alertTypes.map((type) {
                return DropdownMenuItem(
                  value: type,
                  child: Text(type.toUpperCase()),
                );
              }).toList(),
              onChanged: (value) {
                setState(() => _selectedAlertType = value!);
              },
            ),
            const SizedBox(height: 24),

            // Send Button
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _sendTestAlert,
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send),
              label: Text(_isLoading ? 'Sending...' : 'Send Alert'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: theme.primary,
                foregroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 16),

            // Quick Test Buttons
            const Divider(),
            const SizedBox(height: 8),
            const Text(
              'Quick Tests:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildQuickTestButton(
                  'Earthquake',
                  'earthquake',
                  'critical',
                  Icons.terrain,
                ),
                _buildQuickTestButton(
                  'Flood',
                  'flood',
                  'high',
                  Icons.water,
                ),
                _buildQuickTestButton(
                  'Fire',
                  'fire',
                  'high',
                  Icons.local_fire_department,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickTestButton(
    String label,
    String type,
    String severity,
    IconData icon,
  ) {
    return ElevatedButton.icon(
      onPressed: _isLoading
          ? null
          : () {
              _titleController.text = '$label Alert';
              _messageController.text =
                  'This is a test $label alert. Please take necessary precautions.';
              _selectedAlertType = type;
              _selectedSeverity = severity;
              setState(() {});
            },
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }

  Color _getSeverityColor(String severity) {
    switch (severity) {
      case 'low':
        return Colors.green;
      case 'medium':
        return Colors.orange;
      case 'high':
        return Colors.deepOrange;
      case 'critical':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }
}
