import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import '../models/journal_entry.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/notion_service.dart';

class DailyReflectionScreen extends StatefulWidget {
  const DailyReflectionScreen({super.key});

  @override
  State<DailyReflectionScreen> createState() => _DailyReflectionScreenState();
}

class _DailyReflectionScreenState extends State<DailyReflectionScreen> {
  final TextEditingController _reflectionController = TextEditingController();
  final TextEditingController _intentionController = TextEditingController();
  double _moodValue = 3.0;
  bool _isSaved = false;

  @override
  void initState() {
    super.initState();
    _loadReflection();
  }

  @override
  void dispose() {
    _reflectionController.dispose();
    _intentionController.dispose();
    super.dispose();
  }

  Future<void> _loadReflection() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    
    // Try to load from Firestore first
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('daily_reflections')
            .doc(today)
            .get();
        
        if (doc.exists) {
          final data = doc.data() ?? {};
          setState(() {
            _reflectionController.text = data['reflection'] ?? '';
            _intentionController.text = data['intention'] ?? '';
            _moodValue = (data['mood'] ?? 3.0).toDouble().clamp(1.0, 5.0);
            _isSaved = _reflectionController.text.isNotEmpty || _intentionController.text.isNotEmpty;
          });
          return;
        }
      } catch (e) {
        debugPrint('Error loading from Firestore: $e');
      }
    }
    
    // Fall back to local storage
    setState(() {
      _reflectionController.text = prefs.getString('reflection_$today') ?? '';
      _intentionController.text = prefs.getString('intention_$today') ?? '';
      _moodValue = (prefs.getDouble('mood_$today') ?? 3.0).clamp(1.0, 5.0);
      _isSaved = _reflectionController.text.isNotEmpty || _intentionController.text.isNotEmpty;
    });
  }

  Future<void> _saveReflection() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    
    debugPrint('Daily Reflection: Saving for date: $today');
    debugPrint('Daily Reflection: Reflection text length: ${_reflectionController.text.length}');
    debugPrint('Daily Reflection: Mood value: $_moodValue');
    
    // Save to local storage
    await prefs.setString('reflection_$today', _reflectionController.text);
    await prefs.setString('intention_$today', _intentionController.text);
    await prefs.setDouble('mood_$today', _moodValue);

    // Save to Firestore
    final user = FirebaseAuth.instance.currentUser;
    debugPrint('Daily Reflection: Current user: ${user?.uid}');
    if (user != null) {
      try {
        final moodLabel = _getMoodLabelForTracker(_moodValue.toInt());
        debugPrint('Daily Reflection: Saving to Firestore with mood_label: $moodLabel');
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('daily_reflections')
            .doc(today)
            .set({
          'reflection': _reflectionController.text,
          'intention': _intentionController.text,
          'mood': _moodValue,
          'mood_label': moodLabel,
          'timestamp': DateTime.now().toIso8601String(),
        }, SetOptions(merge: true));
        debugPrint('Daily Reflection: Successfully saved to Firestore');
      } catch (e) {
        debugPrint('Daily Reflection: Error saving to Firestore: $e');
      }
    } else {
      debugPrint('Daily Reflection: No user logged in, skipping Firestore save');
    }

    // Also save to journal entries for mood tracker sync
    final moodLabel = _getMoodLabelForTracker(_moodValue.toInt());
    final journalEntry = JournalEntry(
      text: _reflectionController.text.isNotEmpty 
        ? _reflectionController.text 
        : 'Daily reflection',
      timestamp: DateTime.now(),
      mood: moodLabel,
    );

    // Load existing entries and update today's entry
    final raw = prefs.getString('journal_entries_v1');
    List<JournalEntry> entries = [];
    if (raw != null) {
      try {
        final decoded = json.decode(raw);
        if (decoded is List<dynamic>) {
          for (final item in decoded) {
            try {
              if (item is Map<String, dynamic>) {
                entries.add(JournalEntry.fromJson(item));
              }
            } catch (itemError) {
              debugPrint('Skipped invalid reflection entry: $itemError');
            }
          }
        }
        // Remove today's entry if it exists
        entries.removeWhere((e) => e.timestamp.toIso8601String().substring(0, 10) == today);
      } catch (e) {
        debugPrint('Error parsing reflection entries: $e');
      }
    }
    // Add the new entry
    entries.add(journalEntry);
    await prefs.setString('journal_entries_v1', json.encode(entries.map((e) => e.toJson()).toList()));

    // Fire-and-forget Notion sync
    final moodLabelForNotion = _getMoodLabelForTracker(_moodValue.toInt());
    NotionService().addReflection(
      date: today,
      moodValue: _moodValue,
      moodLabel: moodLabelForNotion,
      reflection: _reflectionController.text,
      intention: _intentionController.text,
    ).ignore();

    if (mounted) {
      setState(() => _isSaved = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✓ Your reflection has been saved'),
          backgroundColor: Color(0xFF00E6A8),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  String _getMoodLabelForTracker(int value) {
    switch (value) {
      case 1:
        return 'Sad';
      case 2:
        return 'Anxious';
      case 3:
        return 'Neutral';
      case 4:
        return 'Calm';
      case 5:
        return 'Happy';
      default:
        return 'Neutral';
    }
  }

  String _getMoodLabel(double value) {
    switch (value.toInt()) {
      case 1:
        return '😢 Struggling';
      case 2:
        return '😕 Difficult';
      case 3:
        return '😐 Neutral';
      case 4:
        return '🙂 Good';
      case 5:
        return '😄 Excellent';
      default:
        return 'Neutral';
    }
  }

  Color _getMoodColor(double value) {
    switch (value.toInt()) {
      case 1:
        return const Color(0xFFFF6B6B); // Red
      case 2:
        return const Color(0xFFFFB347); // Orange
      case 3:
        return const Color(0xFFFFC107); // Yellow
      case 4:
        return const Color(0xFF5EE2D7); // Cyan
      case 5:
        return const Color(0xFF00E6A8); // Green
      default:
        return const Color(0xFF5EE2D7);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily Reflection'),
        backgroundColor: const Color(0xFF0A1F24),
        elevation: 0,
        centerTitle: true,
      ),
      backgroundColor: const Color(0xFF051115),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Reflection Section
            Text(
              'Reflect on your day',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0F3038).withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF5EE2D7).withValues(alpha: 0.3),
                ),
              ),
              child: TextField(
                controller: _reflectionController,
                maxLines: 5,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText:
                      'What happened today? How did you feel? What are you grateful for?',
                  hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
            ),
            const SizedBox(height: 28),

            // Tomorrow's Intention Section
            Text(
              'Set tomorrow\'s intention',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0F3038).withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF00D9FF).withValues(alpha: 0.3),
                ),
              ),
              child: TextField(
                controller: _intentionController,
                maxLines: 2,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'One sentence intention for tomorrow...',
                  hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
            ),
            const SizedBox(height: 28),

            // Mood Slider Section
            Text(
              'Choose your mood',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0F3038).withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _getMoodColor(_moodValue).withValues(alpha: 0.4),
                  width: 2,
                ),
              ),
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(
                    _getMoodLabel(_moodValue),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      color: _getMoodColor(_moodValue),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Slider(
                    value: _moodValue,
                    min: 1.0,
                    max: 5.0,
                    divisions: 4,
                    activeColor: _getMoodColor(_moodValue),
                    inactiveColor: Colors.white.withValues(alpha: 0.2),
                    onChanged: (value) {
                      setState(() => _moodValue = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '😢',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      Text(
                        '😄',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Save Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saveReflection,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _getMoodColor(_moodValue),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  _isSaved ? '✓ Reflection saved' : 'Save reflection',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Info text
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0A1F24).withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Your daily reflections are saved locally on your device and help you track your emotional journey over time.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
