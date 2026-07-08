import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/notification_service.dart';
import '../services/notion_service.dart';

const _usernameKey = 'nightnest_username_v1';
const _audioPreferenceKey = 'nightnest_audio_enabled_v1';
const _notificationsEnabledKey = 'nightnest_notifications_enabled_v1';
const _notificationHourKey = 'nightnest_notification_hour_v1';
const _notificationMinuteKey = 'nightnest_notification_minute_v1';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _usernameController = TextEditingController();
  bool _isLoading = true;
  bool _audioEnabled = true;
  bool _notificationsEnabled = false;
  int _notificationHour = 21; // 9 PM default
  int _notificationMinute = 0;
  Map<String, dynamic>? _familyData;

  // Notion
  final TextEditingController _notionTokenController = TextEditingController();
  final TextEditingController _notionDbIdController = TextEditingController();
  bool _isSyncingNotion = false;
  String? _notionTestResult;
  bool _notionTestSuccess = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadFamilyStatus();
  }

  Future<void> _loadFamilyStatus() async {
    final family = await _getUserFamily();
    setState(() {
      _familyData = family;
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _notionTokenController.dispose();
    _notionDbIdController.dispose();
    super.dispose();
  }

  Widget _buildFamilyStatusItem({
    required IconData icon,
    required String label,
    required String value,
    bool isCode = false,
  }) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF00E6A8), size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontFamily: isCode ? 'monospace' : null,
                  fontWeight: isCode ? FontWeight.bold : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get();

        if (doc.exists) {
          final data = doc.data();
          setState(() {
            _usernameController.text = data?['username'] ?? '';
            _audioEnabled = data?['audioEnabled'] ?? true;
            _isLoading = false;
          });

          // Save to local storage for offline access
          if (data?['username'] != null) {
            await prefs.setString(_usernameKey, data!['username']);
          }
          await prefs.setBool(_audioPreferenceKey, _audioEnabled);
          return;
        }
      } catch (e) {
        if (e is FirebaseException && e.code == 'permission-denied') {
          debugPrint('Permission denied. Please check Firestore rules.');
        } else {
          debugPrint('Error loading from Firestore: $e');
        }
      }
    }

    // Fall back to local storage
    setState(() {
      _usernameController.text = prefs.getString(_usernameKey) ?? '';
      _audioEnabled = prefs.getBool(_audioPreferenceKey) ?? true;
      _notificationsEnabled = prefs.getBool(_notificationsEnabledKey) ?? false;
      _notificationHour = prefs.getInt(_notificationHourKey) ?? 21;
      _notificationMinute = prefs.getInt(_notificationMinuteKey) ?? 0;
      _isLoading = false;
    });

    // Load Notion credentials (always from local storage)
    final notionService = NotionService();
    _notionTokenController.text = await notionService.getToken() ?? '';
    _notionDbIdController.text = await notionService.getDatabaseId() ?? '';
  }

  Future<void> _scheduleNotifications() async {
    final prefs = await SharedPreferences.getInstance();

    if (_notificationsEnabled) {
      // Schedule the notification
      await NotificationService().scheduleNightAffirmation(
        hour: _notificationHour,
        minute: _notificationMinute,
      );

      // Save preferences
      await prefs.setBool(_notificationsEnabledKey, true);
      await prefs.setInt(_notificationHourKey, _notificationHour);
      await prefs.setInt(_notificationMinuteKey, _notificationMinute);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Night affirmations scheduled for ${_notificationHour.toString().padLeft(2, '0')}:${_notificationMinute.toString().padLeft(2, '0')}',
            ),
          ),
        );
      }
    } else {
      // Cancel notifications
      await NotificationService().cancelAllNotifications();
      await prefs.setBool(_notificationsEnabledKey, false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Night affirmations disabled')),
        );
      }
    }
  }

  Future<void> _saveUsername() async {
    final prefs = await SharedPreferences.getInstance();
    final username = _usernameController.text.trim();
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (username.isNotEmpty) {
      // Save locally
      await prefs.setString(_usernameKey, username);

      // Save to Firestore if authenticated
      if (uid != null) {
        try {
          await FirebaseFirestore.instance.collection('users').doc(uid).set({
            'username': username,
            'lastUpdated': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('Error saving to Firestore: $e');
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Username saved')));
      }
    } else {
      // Clear locally
      await prefs.remove(_usernameKey);

      // Clear in Firestore if authenticated
      if (uid != null) {
        try {
          await FirebaseFirestore.instance.collection('users').doc(uid).set({
            'username': FieldValue.delete(),
            'lastUpdated': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('Error clearing username in Firestore: $e');
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Username cleared')));
      }
    }
  }

  // ─── Notion ───────────────────────────────────────────────────────────────

  Future<void> _saveNotionCredentials() async {
    final token = _notionTokenController.text.trim();
    final dbId = _notionDbIdController.text.trim();
    await NotionService().saveCredentials(token: token, databaseId: dbId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notion credentials saved')),
      );
    }
  }

  Future<void> _testNotionConnection() async {
    setState(() {
      _isSyncingNotion = true;
      _notionTestResult = null;
    });
    final result = await NotionService().testConnection();
    if (mounted) {
      setState(() {
        _isSyncingNotion = false;
        _notionTestResult = result['message'] as String?;
        _notionTestSuccess = result['success'] == true;
      });
    }
  }

  // ─── Family ───────────────────────────────────────────────────────────────

  Future<void> _createFamily() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error: User not authenticated')),
      );
      return;
    }

    // Generate a 6-digit numeric code
    final code = (100000 + (DateTime.now().millisecondsSinceEpoch % 900000)).toString();
    
    try {
      // Save to Firestore
      await FirebaseFirestore.instance
          .collection('families')
          .doc(code)
          .set({
            'code': code,
            'memberIds': [uid],
            'babyName': 'Our Baby',
            'createdAt': FieldValue.serverTimestamp(),
            'createdBy': uid,
          });

      // Save family code to user's profile
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set({'familyCode': code}, SetOptions(merge: true));

      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Family Code Created'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Share this code with your partner:'),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF003A3F),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    code,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 4,
                      color: Color(0xFF00E6A8),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Family creation error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error creating family code: ${_formatFirebaseError(e)}'),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  String _formatFirebaseError(dynamic error) {
    final errorString = error.toString();
    if (errorString.contains('PERMISSION_DENIED')) {
      return 'Permission denied. Check Firestore security rules.';
    } else if (errorString.contains('UNAUTHENTICATED')) {
      return 'Not authenticated. Please sign in.';
    } else if (errorString.contains('FAILED_PRECONDITION')) {
      return 'Firebase not properly initialized.';
    }
    return errorString.length > 100 ? '${errorString.substring(0, 100)}...' : errorString;
  }

  Future<Map<String, dynamic>?> _getUserFamily() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;

    try {
      // Get user's family code from their profile
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();

      final familyCode = userDoc.data()?['familyCode'] as String?;
      if (familyCode == null) return null;

      // Fetch the family document
      final familyDoc = await FirebaseFirestore.instance
          .collection('families')
          .doc(familyCode)
          .get();

      if (familyDoc.exists) {
        return {
          'code': familyCode,
          ...familyDoc.data()!,
        };
      }
    } catch (e) {
      debugPrint('❌ Error fetching family: $e');
    }
    return null;
  }

  Future<void> _joinFamily() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error: User not authenticated')),
      );
      return;
    }

    final codeController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join with Code'),
        content: TextField(
          controller: codeController,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(
            hintText: 'Enter 6-digit code',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final code = codeController.text.trim();
              final messenger = ScaffoldMessenger.of(context);
              final dialogNavigator = Navigator.of(ctx);
              if (code.length != 6) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('Code must be 6 digits')),
                );
                return;
              }

              try {
                debugPrint('📖 Step 1: Reading family doc with code: $code');
                final familyDoc = await FirebaseFirestore.instance
                    .collection('families')
                    .doc(code)
                    .get();
                debugPrint('✅ Step 1 SUCCESS');

                if (!familyDoc.exists) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Invalid code - family not found')),
                  );
                  return;
                }

                debugPrint('✅ Family exists. Current members: ${familyDoc['memberIds']}');

                // Add user to family
                final memberIds = List<String>.from(familyDoc['memberIds'] ?? []);
                if (!memberIds.contains(uid)) {
                  memberIds.add(uid);
                  debugPrint('🔄 Step 2: Updating family to add user $uid. New members: $memberIds');
                  await FirebaseFirestore.instance
                      .collection('families')
                      .doc(code)
                      .update({'memberIds': memberIds});
                  debugPrint('✅ Step 2 SUCCESS - Family updated');
                }

                // Save family code to user's profile
                debugPrint('💾 Step 3: Saving family code to user profile');
                await FirebaseFirestore.instance
                    .collection('users')
                    .doc(uid)
                    .set({'familyCode': code}, SetOptions(merge: true));
                debugPrint('✅ Step 3 SUCCESS - User profile updated');

                if (mounted) {
                  dialogNavigator.pop();
                  messenger.showSnackBar(
                    const SnackBar(content: Text('✅ Joined family successfully!')),
                  );
                }
              } catch (e) {
                final errorStr = e.toString();
                debugPrint('❌ ERROR: $errorStr');
                
                // Try to identify which step failed
                if (errorStr.contains('Step 1') || errorStr.contains('Reading')) {
                  debugPrint('FAILED AT: Reading family document');
                } else if (errorStr.contains('Step 2') || errorStr.contains('Updating')) {
                  debugPrint('FAILED AT: Updating family memberIds');
                } else if (errorStr.contains('Step 3') || errorStr.contains('profile')) {
                  debugPrint('FAILED AT: Saving to user profile');
                }
                
                String userMessage = _formatFirebaseError(e);
                if (errorStr.contains('PERMISSION_DENIED')) {
                  userMessage += ' (Check Firestore rules - rules may not have deployed)';
                }
                
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error: $userMessage'),
                      duration: const Duration(seconds: 6),
                    ),
                  );
                }
              }
            },
            child: const Text('Join'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.pushReplacementNamed(context, '/main');
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Settings'),
          backgroundColor: const Color(0xFF071A2B),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pushReplacementNamed(context, '/main'),
          ),
        ),
        body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF071A2B), Color(0xFF003A3F), Color(0xFF003A66)],
          ),
        ),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Family Connection Status Card - Prominent at top
            if (_familyData != null)
              Card(
                elevation: 8,
                color: const Color(0xFF00E6A8).withValues(alpha: 0.15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(
                    color: Color(0xFF00E6A8),
                    width: 2,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00E6A8),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.check_circle,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Family Connected ✅',
                              style: TextStyle(
                                color: Color(0xFF00E6A8),
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _buildFamilyStatusItem(
                        icon: Icons.child_care,
                        label: 'Baby',
                        value: _familyData!['babyName'] ?? 'Our Baby',
                      ),
                      const SizedBox(height: 12),
                      _buildFamilyStatusItem(
                        icon: Icons.people,
                        label: 'Members',
                        value: '${(_familyData!['memberIds'] as List).length} connected',
                      ),
                      const SizedBox(height: 12),
                      _buildFamilyStatusItem(
                        icon: Icons.vpn_key,
                        label: 'Code',
                        value: _familyData!['code'] as String,
                        isCode: true,
                      ),
                    ],
                  ),
                ),
              )
            else
              Card(
                elevation: 4,
                color: Colors.white.withValues(alpha: 0.05),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.person_add,
                          color: Colors.white70,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'No Family Connected',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Create or join one below',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 24),

            // Username Section
            Card(
              elevation: 4,
              color: Colors.white.withValues(alpha: 0.1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: const Color(0xFF00E6A8).withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Username',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'This name will be shown to others in chat',
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _usernameController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Username',
                        labelStyle: const TextStyle(color: Colors.white70),
                        hintText: 'Enter your username',
                        hintStyle: const TextStyle(color: Colors.white38),
                        prefixIcon: const Icon(Icons.person, color: Color(0xFF00E6A8)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white38),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF00E6A8), width: 2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _saveUsername,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00E6A8),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Save Username'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Night Affirmations Section
            Card(
              elevation: 4,
              color: Colors.white.withValues(alpha: 0.1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: const Color(0xFF5EE2D7).withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Night Affirmations 🌙',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Receive a calming affirmation at bedtime',
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Enable notifications',
                        style: TextStyle(color: Colors.white),
                      ),
                      value: _notificationsEnabled,
                      onChanged: (value) {
                        setState(() => _notificationsEnabled = value);
                        _scheduleNotifications();
                      },
                      activeThumbColor: const Color(0xFF00E6A8),
                      activeTrackColor: const Color(0xFF00E6A8).withValues(alpha: 0.3),
                    ),
                    if (_notificationsEnabled) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Notification time',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButton<int>(
                              value: _notificationHour,
                              isExpanded: true,
                              dropdownColor: const Color(0xFF003A3F),
                              items: List.generate(24, (i) => i)
                                  .map(
                                    (h) => DropdownMenuItem(
                                      value: h,
                                      child: Text(
                                        h.toString().padLeft(2, '0'),
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _notificationHour = value);
                                  _scheduleNotifications();
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            ':',
                            style: TextStyle(color: Colors.white, fontSize: 18),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButton<int>(
                              value: _notificationMinute,
                              isExpanded: true,
                              dropdownColor: const Color(0xFF003A3F),
                              items: [0, 15, 30, 45]
                                  .map(
                                    (m) => DropdownMenuItem(
                                      value: m,
                                      child: Text(
                                        m.toString().padLeft(2, '0'),
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _notificationMinute = value);
                                  _scheduleNotifications();
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Family & Partners Section
            Card(
              elevation: 4,
              color: Colors.white.withValues(alpha: 0.1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: const Color(0xFFFF69B4).withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Family & Partners 👨‍👩‍👧',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Share a unique code with your partner to sync feeds, sleep, and nappy changes',
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _createFamily,
                      icon: const Icon(Icons.add),
                      label: const Text('Create Family Code'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF69B4),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _joinFamily,
                      icon: const Icon(Icons.login),
                      label: const Text('Join with Code'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4B0082),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Family Display
                    const Text(
                      'Share your family code with your partner above',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Children Profiles Section
            Card(
              color: Colors.white.withValues(alpha: 0.1),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Children 👶',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Manage profiles for your children and track each one separately',
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () => Navigator.pushNamed(context, '/children'),
                      icon: const Icon(Icons.child_care),
                      label: const Text('Manage Child Profiles'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00E6A8),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Notion Sync Section
            Card(
              elevation: 4,
              color: Colors.white.withValues(alpha: 0.1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.5),
                  width: 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Notion Sync 📓',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Automatically push journals, feeds, sleep, nappy changes, and reflections to a Notion database.',
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    // Setup link
                    GestureDetector(
                      onTap: () async {
                        const url = 'https://www.notion.so/my-integrations';
                        final uri = Uri.parse(url);
                        if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Could not open notion.so/my-integrations'),
                              ),
                            );
                          }
                        }
                      },
                      child: const Text(
                        '📋 View setup instructions',
                        style: TextStyle(
                          color: Color(0xFF8B5CF6),
                          decoration: TextDecoration.underline,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Token field
                    TextField(
                      controller: _notionTokenController,
                      obscureText: true,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Integration Token',
                        labelStyle: const TextStyle(color: Colors.white70),
                        hintText: 'secret_...',
                        hintStyle: const TextStyle(color: Colors.white38),
                        prefixIcon: const Icon(Icons.key, color: Color(0xFF8B5CF6)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white38),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF8B5CF6), width: 2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Database ID field
                    TextField(
                      controller: _notionDbIdController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Database ID',
                        labelStyle: const TextStyle(color: Colors.white70),
                        hintText: 'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx',
                        hintStyle: const TextStyle(color: Colors.white38),
                        prefixIcon: const Icon(Icons.storage, color: Color(0xFF8B5CF6)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Colors.white38),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFF8B5CF6), width: 2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Save credentials button
                    ElevatedButton.icon(
                      onPressed: _saveNotionCredentials,
                      icon: const Icon(Icons.save),
                      label: const Text('Save Credentials'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8B5CF6),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    // Test connection button
                    ElevatedButton.icon(
                      onPressed: _isSyncingNotion ? null : _testNotionConnection,
                      icon: _isSyncingNotion
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.wifi_tethering),
                      label: const Text('Test Connection'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.15),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    if (_notionTestResult != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: (_notionTestSuccess
                                  ? const Color(0xFF00E6A8)
                                  : Colors.red.shade400)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _notionTestSuccess
                                ? const Color(0xFF00E6A8)
                                : Colors.red.shade400,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _notionTestSuccess ? Icons.check_circle : Icons.error,
                              color: _notionTestSuccess
                                  ? const Color(0xFF00E6A8)
                                  : Colors.red.shade400,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _notionTestResult!,
                                style: TextStyle(
                                  color: _notionTestSuccess
                                      ? const Color(0xFF00E6A8)
                                      : Colors.red.shade300,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // App Information Section
            Card(
              color: Colors.white.withValues(alpha: 0.1),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'About',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Night Nest v1.0.0',
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'An emotional support tool for all parents',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Google AdSense Banner
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.white.withValues(alpha: 0.05),
              ),
              padding: const EdgeInsets.all(8),
              child: HtmlElementView(
                viewType: 'google-ads-banner',
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
