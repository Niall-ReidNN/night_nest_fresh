import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/journal_entry.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class MoodTrackerScreen extends StatefulWidget {
  const MoodTrackerScreen({super.key});

  @override
  State<MoodTrackerScreen> createState() => _MoodTrackerScreenState();
}

class _MoodTrackerScreenState extends State<MoodTrackerScreen> {
  final List<JournalEntry> _entries = [];
  final List<Map<String, dynamic>> _dailyReflections = [];
  static const _prefsKey = 'journal_entries_v1';
  StreamSubscription? _reflectionsSubscription;

  final Map<String, String> _moodEmoji = {
    'Happy': '😊',
    'Calm': '😌',
    'Neutral': '😐',
    'Sad': '😢',
    'Anxious': '😟',
  };

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void dispose() {
    _reflectionsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadEntries() async {
    final user = FirebaseAuth.instance.currentUser;
    debugPrint('Mood Tracker: Loading entries for user: ${user?.uid}');
    
    // Listen to Firestore in real-time
    if (user != null) {
      try {
        _reflectionsSubscription?.cancel();
        _reflectionsSubscription = FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('daily_reflections')
            .orderBy('timestamp', descending: true)
            .limit(30)
            .snapshots()
            .listen(
          (snapshot) {
            debugPrint('Mood Tracker: Real-time update - Found ${snapshot.docs.length} reflections');
            setState(() {
              _entries.clear();
              _dailyReflections.clear();
              for (var doc in snapshot.docs) {
                final data = doc.data();
                debugPrint('Mood Tracker: Processing reflection from ${data['timestamp']}');
                final entry = JournalEntry(
                  text: data['reflection'] ?? 'Daily reflection',
                  timestamp: DateTime.parse(data['timestamp'] ?? DateTime.now().toIso8601String()),
                  mood: data['mood_label'],
                );
                _entries.add(entry);
                _dailyReflections.add(data);
              }
            });
          },
          onError: (e) {
            debugPrint('Mood Tracker: Error loading real-time reflections: $e');
            _loadEntriesFromLocalStorage();
          },
        );
        return;
      } catch (e) {
        debugPrint('Mood Tracker: Error setting up listener: $e');
      }
    } else {
      debugPrint('Mood Tracker: No user logged in');
    }
    
    // Fall back to local storage
    _loadEntriesFromLocalStorage();
  }

  void _loadEntriesFromLocalStorage() async {
    debugPrint('Mood Tracker: Loading from local storage');
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) {
      debugPrint('Mood Tracker: No local entries found');
      return;
    }
    try {
      final decoded = json.decode(raw);
      if (decoded is! List<dynamic>) {
        debugPrint('Mood Tracker: Data is not a list, skipping');
        return;
      }
      
      final list = decoded;
      setState(() {
        _entries.clear();
        _dailyReflections.clear();
        for (final item in list) {
          try {
            if (item is Map<String, dynamic>) {
              final entry = JournalEntry.fromJson(item);
              _entries.add(entry);
            }
          } catch (itemError) {
            debugPrint('Mood Tracker: Skipped invalid entry: $itemError');
          }
        }
      });
      debugPrint('Mood Tracker: Loaded ${_entries.length} entries from local storage');
    } catch (e) {
      debugPrint('Mood Tracker: Error parsing local storage: $e');
    }
  }

  /// Build a map from Date (yyyy-mm-dd) to latest mood for that day
  Map<String, String> _computeDailyMood() {
    final Map<String, String> map = {};
    for (final e in _entries) {
      final key = e.timestamp.toIso8601String().substring(0, 10);
      // prefer the later entry (we iterate in insertion order, so overwrite is fine)
      if (e.mood != null) map[key] = e.mood!;
    }
    return map;
  }

  List<DateTime> _lastNDays(int n) {
    final today = DateTime.now();
    return List.generate(
      n,
      (i) => DateTime(
        today.year,
        today.month,
        today.day,
      ).subtract(Duration(days: i)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final daily = _computeDailyMood();
    final days = _lastNDays(14);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mood Tracker'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh entries',
            onPressed: _loadEntries,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Last 14 days',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 110,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: days.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final d = days[idx];
                  final key = d.toIso8601String().substring(0, 10);
                  final mood = daily[key];
                  final emoji = mood != null ? (_moodEmoji[mood] ?? '') : '-';
                  return Column(
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: Theme.of(context).cardColor,
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 28),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Daily Reflections',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _dailyReflections.isEmpty
                  ? const Center(child: Text('No reflections yet'))
                  : ListView.builder(
                      itemCount: _dailyReflections.length,
                      itemBuilder: (context, i) {
                        final reflection = _dailyReflections[i];
                        final timestamp = DateTime.parse(reflection['timestamp'] ?? DateTime.now().toIso8601String());
                        final moodEmoji = _moodEmoji[reflection['mood_label']] ?? '😐';
                        
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _formatDateTimeUK(timestamp),
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                    Chip(
                                      backgroundColor: const Color(0xFF5EE2D7),
                                      label: Text(
                                        '$moodEmoji ${reflection['mood_label'] ?? 'Neutral'}',
                                        style: const TextStyle(fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if ((reflection['reflection'] ?? '').isNotEmpty) ...[
                                  const Text(
                                    'Reflection:',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF5EE2D7)),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    reflection['reflection'] ?? '',
                                    style: const TextStyle(fontSize: 14),
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if ((reflection['intention'] ?? '').isNotEmpty) ...[
                                  const Text(
                                    'Tomorrow\'s Intention:',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF00E6A8)),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    reflection['intention'] ?? '',
                                    style: const TextStyle(fontSize: 14),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTimeUK(DateTime t) {
    final day = t.day.toString().padLeft(2, '0');
    final month = t.month.toString().padLeft(2, '0');
    final year = t.year.toString();
    final hour = t.hour.toString().padLeft(2, '0');
    final minute = t.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }
}
