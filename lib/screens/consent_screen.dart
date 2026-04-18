import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

const _consentKey = 'nightnest_consent_v1';
const _usernameKey = 'nightnest_username_v1';

class ConsentScreen extends StatefulWidget {
  const ConsentScreen({super.key});

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  bool _acceptedEula = false;
  bool _acceptedPrivacy = false;
  bool _acknowledgedDisclaimer = false;
  final TextEditingController _usernameController = TextEditingController();

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<String> _loadLegalDocument(String assetPath) async {
    try {
      return await rootBundle.loadString(assetPath);
    } catch (e) {
      return 'Unable to load document: $e';
    }
  }

  void _showDocument(String title, String assetPath) {
    showDialog(
      context: context,
      builder: (context) => FutureBuilder<String>(
        future: _loadLegalDocument(assetPath),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return AlertDialog(
              title: Text(title),
              content: const Center(child: CircularProgressIndicator()),
            );
          }

          return AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(
              child: SelectableText(snapshot.data ?? 'Unable to load document'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _continue() {
    if (_acceptedEula && _acceptedPrivacy && _acknowledgedDisclaimer) {
      _saveConsentAndContinue();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please accept all items to continue')),
      );
    }
  }

  Future<void> _saveConsentAndContinue() async {
    final prefs = await SharedPreferences.getInstance();
    final username = _usernameController.text.trim();
    if (username.isNotEmpty) {
      await prefs.setString(_usernameKey, username);
    } else {
      // If user didn't provide a username, ensure none is stored
      await prefs.remove(_usernameKey);
    }
    await prefs.setBool(_consentKey, true);
    // Navigate directly to main screen
    if (mounted) Navigator.pushReplacementNamed(context, '/main');
  }

  Future<void> _continueAnonymously() async {
    // Mark consent as given and continue
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_consentKey, true);
    // Remove any stored username when continuing anonymously
    await prefs.remove(_usernameKey);
    // Navigate directly to main screen
    if (mounted) Navigator.pushReplacementNamed(context, '/main');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Consent & Terms')),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            const Text(
              'Disclaimer',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Night Nest is an emotional support tool designed to help you reflect and track feelings. It is not a medical device and does not provide medical diagnoses, treatment, or professional therapy. If you are in crisis or need medical or psychiatric assistance, please seek immediate help from a qualified professional or emergency services.',
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 12),
            const Text(
              'Please review and accept the following to continue:',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _acceptedEula,
              onChanged: (v) => setState(() => _acceptedEula = v ?? false),
              title: const Text(
                'I agree to the End User License Agreement (EULA)',
              ),
            ),
            CheckboxListTile(
              value: _acceptedPrivacy,
              onChanged: (v) => setState(() => _acceptedPrivacy = v ?? false),
              title: const Text('I have read and accept the Privacy Policy'),
            ),
            CheckboxListTile(
              value: _acknowledgedDisclaimer,
              onChanged: (v) =>
                  setState(() => _acknowledgedDisclaimer = v ?? false),
              title: const Text(
                'I acknowledge Night Nest is not a diagnostic tool',
              ),
            ),
            const SizedBox(height: 12),
            // Optional username input for sign-in/display
            TextField(
              controller: _usernameController,
              decoration: const InputDecoration(
                labelText: 'Choose a username (optional)',
                hintText: 'This name will be shown to others',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            // Document viewing section
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                border: Border.all(color: Colors.blue.shade200),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Review Our Documents:',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.description),
                    label: const Text('EULA'),
                    onPressed: () {
                      _showDocument('End User License Agreement', 'assets/legal/eula.txt');
                    },
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.description),
                    label: const Text('Privacy Policy'),
                    onPressed: () {
                      _showDocument('Privacy Policy', 'assets/legal/privacy_policy.txt');
                    },
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.description),
                    label: const Text('Terms of Service'),
                    onPressed: () {
                      _showDocument('Terms of Service', 'assets/legal/terms_of_service.txt');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _continue,
                    child: const Text('Continue'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _continueAnonymously,
                    child: const Text('Continue anonymously'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
      ),
    );
  }
}
