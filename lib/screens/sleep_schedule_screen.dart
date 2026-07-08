import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'package:uuid/uuid.dart';
import '../models/sleep_schedule.dart';
import '../models/nappy_change.dart';
import '../services/notion_service.dart';

class SleepScheduleScreen extends StatefulWidget {
  const SleepScheduleScreen({super.key});

  @override
  State<SleepScheduleScreen> createState() => _SleepScheduleScreenState();
}

class _SleepScheduleScreenState extends State<SleepScheduleScreen> {
  final List<SleepEntry> _entries = [];
  final List<NappyChange> _nappyChanges = [];
  StreamSubscription? _entriesSubscription;
  StreamSubscription? _nappyChangesSubscription;
  DateTime _selectedDate = DateTime.now();
  SleepEntry? _activeEntry; // Currently ongoing sleep/feed
  String? _familyCode; // Family code if user is in a family

  final Map<String, IconData> _typeIcons = {
    'sleep': Icons.nights_stay,
    'feed': Icons.local_dining_rounded,
    'nappy': Icons.cleaning_services,
  };

  final Map<String, Color> _typeColors = {
    'sleep': const Color(0xFF9D7FFF),
    'feed': const Color(0xFFFF9D7F),
    'nappy': const Color(0xFFFFA07F),
  };

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void dispose() {
    _entriesSubscription?.cancel();
    _nappyChangesSubscription?.cancel();
    // Save active entry before disposing
    if (_activeEntry != null) {
      _saveActiveEntry(_activeEntry!);
    }
    super.dispose();
  }

  Future<void> _loadEntries() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      try {
        // Get family code from user profile (saved when they created/joined family)
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();

        final familyCode = userDoc.data()?['familyCode'] as String?;
        if (familyCode != null) {
          setState(() {
            _familyCode = familyCode;
          });
          debugPrint('✅ Family code found: $_familyCode');
        }

        _entriesSubscription?.cancel();
        
        final sleepQuery = _familyCode != null
            ? FirebaseFirestore.instance
                .collection('families')
                .doc(_familyCode)
                .collection('sleep_schedule')
            : FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .collection('sleep_schedule');

        _entriesSubscription = sleepQuery
            .orderBy('startTime', descending: true)
            .limit(100)
            .snapshots()
            .listen((snapshot) {
              setState(() {
                _entries.clear();
                for (var doc in snapshot.docs) {
                  final data = doc.data();
                  final entry = SleepEntry.fromJson(data);
                  _entries.add(entry);
                  if (!entry.isCompleted) {
                    _activeEntry = entry;
                  }
                }
                _entries.sort((a, b) => b.startTime.compareTo(a.startTime));
              });
            });

        // Load nappy changes
        _nappyChangesSubscription?.cancel();
        
        final nappyQuery = _familyCode != null
            ? FirebaseFirestore.instance
                .collection('families')
                .doc(_familyCode)
                .collection('nappy_changes')
            : FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .collection('nappy_changes');

        _nappyChangesSubscription = nappyQuery
            .orderBy('timestamp', descending: true)
            .limit(100)
            .snapshots()
            .listen((snapshot) {
              setState(() {
                _nappyChanges.clear();
                for (var doc in snapshot.docs) {
                  final data = doc.data();
                  final change = NappyChange.fromJson(data);
                  _nappyChanges.add(change);
                }
                _nappyChanges.sort((a, b) => b.timestamp.compareTo(a.timestamp));
              });
            });

        // Also attempt to restore any locally-cached active entry (covers cases
        // where the app had an ongoing local session that hasn't been synced).
        await _loadEntriesFromLocalStorage();
        await _loadNappyChangesFromLocalStorage();
        await _restoreActiveEntry();
        return;
      } catch (e) {
        debugPrint('Error loading from Firestore: $e');
      }
    }

    await _loadEntriesFromLocalStorage();
    await _loadNappyChangesFromLocalStorage();
    await _restoreActiveEntry();
  }

  Future<void> _loadEntriesFromLocalStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('sleep_entries_v1');
    if (raw == null) {
      debugPrint('[SLEEP] No local entries found');
      return;
    }

    try {
      final decoded = json.decode(raw);
      if (decoded is! List<dynamic>) {
        debugPrint('[SLEEP] Sleep data is not a list, skipping');
        return;
      }
      
      final list = decoded;
      debugPrint('[SLEEP] Loaded ${list.length} entries from local storage');
      setState(() {
        _entries.clear();
        for (final item in list) {
          try {
            if (item is Map<String, dynamic>) {
              final entry = SleepEntry.fromJson(item);
              _entries.add(entry);
              if (!entry.isCompleted) {
                _activeEntry = entry;
              }
            }
          } catch (itemError) {
            debugPrint('[SLEEP] Skipped invalid entry: $itemError');
          }
        }
        _entries.sort((a, b) => b.startTime.compareTo(a.startTime));
      });
      debugPrint('[SLEEP] After load, _entries has ${_entries.length} items');

      // If there's an active entry, also load it into active entry cache
      if (_activeEntry != null) {
        await _saveActiveEntry(_activeEntry!);
      }
    } catch (e) {
      debugPrint('Error loading from local storage: $e');
    }
  }

  Future<void> _saveActiveEntry(SleepEntry? entry) async {
    final prefs = await SharedPreferences.getInstance();
    if (entry == null) {
      await prefs.remove('active_sleep_entry');
    } else {
      await prefs.setString('active_sleep_entry', json.encode(entry.toJson()));
    }
  }

  Future<void> _restoreActiveEntry() async {
    final prefs = await SharedPreferences.getInstance();
    final activeJson = prefs.getString('active_sleep_entry');
    if (activeJson != null) {
      try {
        final data = json.decode(activeJson) as Map<String, dynamic>;
        final entry = SleepEntry.fromJson(data);

        setState(() {
          _activeEntry = entry;
          // Ensure it's in the entries list
          final index = _entries.indexWhere((e) => e.id == entry.id);
          if (index < 0) {
            _entries.insert(0, entry);
          }
        });
      } catch (e) {
        debugPrint('Error restoring active entry: $e');
      }
    }
  }

  Future<void> _saveSleepEntry(SleepEntry entry) async {
    final user = FirebaseAuth.instance.currentUser;

    // Save to Firestore with loggedBy field
    if (user != null) {
      try {
        final entryData = entry.toJson();
        entryData['loggedBy'] = user.uid; // Add logged by field
        
        final collection = _familyCode != null
            ? FirebaseFirestore.instance
                .collection('families')
                .doc(_familyCode)
                .collection('sleep_schedule')
            : FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .collection('sleep_schedule');
        
        await collection.doc(entry.id).set(entryData);
      } catch (e) {
        debugPrint('Error saving to Firestore: $e');
      }
    }

    // Also save to local storage
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('sleep_entries_v1') ?? '[]';
    try {
      final decoded = json.decode(raw);
      final list = decoded is List<dynamic> ? List.from(decoded) : [];
      
      final index = list.indexWhere((e) {
        try {
          return (e as Map<String, dynamic>)['id'] == entry.id;
        } catch (_) {
          return false;
        }
      });

      if (index >= 0) {
        list[index] = entry.toJson();
      } else {
        list.add(entry.toJson());
      }
      
      await prefs.setString('sleep_entries_v1', json.encode(list));
      debugPrint('[SLEEP] Saved entry: ${entry.type} (${entry.id}), completed=${entry.isCompleted}, time=${entry.startTime}');
      debugPrint('[SLEEP] Total entries in storage: ${list.length}');
    } catch (e) {
      debugPrint('[SLEEP] Error saving to local storage: $e');
    }
  }

  Future<void> _startEntry(String type) async {
    final user = FirebaseAuth.instance.currentUser;
    final entry = SleepEntry(
      id: const Uuid().v4(),
      startTime: DateTime.now(),
      type: type,
      createdAt: DateTime.now(),
      loggedBy: user?.uid,
    );

    setState(() {
      _activeEntry = entry;
      _entries.insert(0, entry);
    });

    await _saveSleepEntry(entry);
    await _saveActiveEntry(entry);
  }

  Future<void> _endEntry(SleepEntry entry, {String? notes}) async {
    final completed = entry.copyWith(
      endTime: DateTime.now(),
      notes: notes,
    );

    debugPrint('[SLEEP] Ending entry: ${entry.type} (${entry.id})');
    debugPrint('[SLEEP] Entry startTime: ${entry.startTime}');
    debugPrint('[SLEEP] Entry now completed: ${completed.isCompleted}');

    setState(() {
      final index = _entries.indexOf(entry);
      if (index >= 0) {
        _entries[index] = completed;
      }
      _activeEntry = null;
    });

    await _saveSleepEntry(completed);
    await _saveActiveEntry(null);
    // Fire-and-forget Notion sync for completed session
    NotionService().addSleepEntry(completed).ignore();
    debugPrint('[SLEEP] After end, total entries in memory: ${_entries.length}');
  }

  Future<void> _addNappyChange(List<String> types, {String? notes}) async {
    final user = FirebaseAuth.instance.currentUser;
    final change = NappyChange(
      id: const Uuid().v4(),
      timestamp: DateTime.now(),
      types: types,
      notes: notes,
      createdAt: DateTime.now(),
      loggedBy: user?.uid,
    );

    setState(() {
      _nappyChanges.insert(0, change);
    });

    await _saveNappyChange(change);
    // Fire-and-forget Notion sync
    NotionService().addNappyChange(change).ignore();
    debugPrint('[NAPPY] Added change: ${types.join(', ')}');
  }

  Future<void> _saveNappyChange(NappyChange change) async {
    final user = FirebaseAuth.instance.currentUser;

    // Save to Firestore if user is logged in
    if (user != null) {
      try {
        final changeData = change.toJson();
        changeData['loggedBy'] = user.uid; // Add logged by field
        
        final collection = _familyCode != null
            ? FirebaseFirestore.instance
                .collection('families')
                .doc(_familyCode)
                .collection('nappy_changes')
            : FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .collection('nappy_changes');
        
        await collection.doc(change.id).set(changeData);
        debugPrint('[NAPPY] Synced to Firestore: ${change.id}');
      } catch (e) {
        debugPrint('[NAPPY] Error syncing to Firestore: $e');
      }
    }

    // Save to local storage
    await _saveNappyChangesToLocalStorage();
  }

  Future<void> _loadNappyChangesFromLocalStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('nappy_changes_v1');
    if (raw == null) {
      debugPrint('[NAPPY] No local changes found');
      return;
    }

    try {
      final decoded = json.decode(raw);
      if (decoded is! List<dynamic>) {
        debugPrint('[NAPPY] Data is not a list, skipping');
        return;
      }
      
      final list = decoded;
      debugPrint('[NAPPY] Loaded ${list.length} changes from local storage');
      setState(() {
        _nappyChanges.clear();
        for (final item in list) {
          try {
            if (item is Map<String, dynamic>) {
              final change = NappyChange.fromJson(item);
              _nappyChanges.add(change);
            }
          } catch (itemError) {
            debugPrint('[NAPPY] Skipped invalid change: $itemError');
          }
        }
        _nappyChanges.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      });
    } catch (e) {
      debugPrint('Error loading nappy changes from local storage: $e');
    }
  }

  Future<void> _saveNappyChangesToLocalStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final list = _nappyChanges.map((c) => c.toJson()).toList();
    await prefs.setString('nappy_changes_v1', json.encode(list));
    debugPrint('[NAPPY] Saved ${list.length} changes to local storage');
  }

  List<SleepEntry> _getEntriesForDate(DateTime date) {
    final result = _entries
        .where((entry) =>
            entry.startTime.year == date.year &&
            entry.startTime.month == date.month &&
            entry.startTime.day == date.day)
        .toList();
    debugPrint('[SLEEP] Getting entries for ${date.month}/${date.day}/${date.year}: Found ${result.length} entries (total in memory: ${_entries.length})');
    for (var e in result) {
      debugPrint('[SLEEP]   - ${e.type} (${e.startTime.hour}:${e.startTime.minute.toString().padLeft(2, '0')}) completed=${e.isCompleted}');
    }
    return result;
  }

  List<NappyChange> _getNappyChangesForDate(DateTime date) {
    final result = _nappyChanges
        .where((change) =>
            change.timestamp.year == date.year &&
            change.timestamp.month == date.month &&
            change.timestamp.day == date.day)
        .toList();
    debugPrint('[NAPPY] Getting changes for ${date.month}/${date.day}/${date.year}: Found ${result.length} changes');
    return result;
  }

  Map<String, dynamic> _calculateDailyStats(DateTime date) {
    final dayEntries = _getEntriesForDate(date);
    final dayNappyChanges = _getNappyChangesForDate(date);
    int totalSleepMinutes = 0;
    int feedCount = 0;
    int nappyChangeCount = dayNappyChanges.length;

    for (final entry in dayEntries) {
      if (entry.type == 'sleep') {
        totalSleepMinutes += entry.calculatedDuration;
      } else if (entry.type == 'feed') {
        feedCount++;
      }
    }

    return {
      'totalSleep': totalSleepMinutes,
      'feedCount': feedCount,
      'nappyChangeCount': nappyChangeCount,
      'sleepHours': (totalSleepMinutes / 60).toStringAsFixed(1),
    };
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return 'Today';
    }
    return '${date.month}/${date.day}/${date.year}';
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  void _showEndEntryDialog(SleepEntry entry) {
    final notesController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('End ${entry.type == 'sleep' ? 'Sleep' : 'Feed'}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Duration: ${entry.calculatedDuration ~/ 60}m ${entry.calculatedDuration % 60}s'),
            const SizedBox(height: 16),
            TextField(
              controller: notesController,
              decoration: InputDecoration(
                hintText: 'Add notes (optional)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              _endEntry(entry, notes: notesController.text);
              Navigator.pop(context);
            },
            child: const Text('End'),
          ),
        ],
      ),
    );
  }

  void _showEntryDetails(SleepEntry entry) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${entry.type == 'sleep' ? '😴 Sleep' : '🍼 Feed'} Details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DetailRow(
              label: 'Start',
              value: _formatTime(entry.startTime),
            ),
            if (entry.endTime != null) ...[
              _DetailRow(
                label: 'End',
                value: _formatTime(entry.endTime!),
              ),
              _DetailRow(
                label: 'Duration',
                value: '${entry.calculatedDuration ~/ 60}m ${entry.calculatedDuration % 60}s',
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _typeColors[entry.type]!.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Ongoing...',
                  style: TextStyle(
                    color: _typeColors[entry.type]!,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
            if (entry.notes != null && entry.notes!.isNotEmpty) ...[
              const SizedBox(height: 8),
              _DetailRow(
                label: 'Notes',
                value: entry.notes!,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showNappyChangeDialog() {
    final selectedTypes = <String>[];
    final notesController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Log Nappy Change'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Type of change:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...NappyChange.availableTypes.map((type) => CheckboxListTile(
                title: Text(_capitalizeFirstLetter(type)),
                value: selectedTypes.contains(type),
                onChanged: (checked) {
                  setState(() {
                    if (checked == true) {
                      selectedTypes.add(type);
                    } else {
                      selectedTypes.remove(type);
                    }
                  });
                },
                dense: true,
                contentPadding: EdgeInsets.zero,
              )),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                decoration: InputDecoration(
                  hintText: 'Add notes (optional)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: selectedTypes.isNotEmpty ? () {
                _addNappyChange(selectedTypes, notes: notesController.text.isNotEmpty ? notesController.text : null);
                Navigator.pop(context);
              } : null,
              child: const Text('Log'),
            ),
          ],
        ),
      ),
    );
  }

  String _capitalizeFirstLetter(String str) {
    if (str.isEmpty) return str;
    return str[0].toUpperCase() + str.substring(1);
  }

  bool _dateMatchesSelected(SleepEntry entry) {
    return entry.startTime.year == _selectedDate.year &&
        entry.startTime.month == _selectedDate.month &&
        entry.startTime.day == _selectedDate.day;
  }

  @override
  Widget build(BuildContext context) {
    final todayStats = _calculateDailyStats(_selectedDate);
    final todayEntries = _getEntriesForDate(_selectedDate);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        // Save active entry before pop
        if (_activeEntry != null) {
          await _saveSleepEntry(_activeEntry!);
          await _saveActiveEntry(_activeEntry!);
        }
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Baby Sleep Schedule'),
          elevation: 0,
          backgroundColor: const Color(0xFF003A3F),
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              // Date Picker
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: () {
                        setState(() {
                          _selectedDate =
                              _selectedDate.subtract(const Duration(days: 1));
                        });
                      },
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text(
                      _formatDate(_selectedDate),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      onPressed: _selectedDate.isBefore(DateTime.now().subtract(const Duration(hours: 1)))
                          ? () {
                              setState(() {
                                _selectedDate =
                                    _selectedDate.add(const Duration(days: 1));
                              });
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
              // Daily Stats
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            icon: Icons.nights_stay,
                            label: 'Sleep',
                            value: '${todayStats['sleepHours']}h',
                            color: const Color(0xFF9D7FFF),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _StatCard(
                            icon: Icons.local_dining_rounded,
                            label: 'Feeds',
                            value: '${todayStats['feedCount']}',
                            color: const Color(0xFFFF9D7F),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            icon: Icons.cleaning_services,
                            label: 'Nappy',
                            value: '${todayStats['nappyChangeCount']}',
                            color: const Color(0xFFFFA07F),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // Active Entry Banner
              if (_activeEntry != null && _dateMatchesSelected(_activeEntry!))
                _ActiveEntryBanner(
                  entry: _activeEntry!,
                  onEnd: () => _showEndEntryDialog(_activeEntry!),
                ),
              // Quick Add Buttons
              if (!(_activeEntry != null && _dateMatchesSelected(_activeEntry!)))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _startEntry('sleep'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF9D7FFF),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              icon: const Icon(Icons.nights_stay),
                              label: const Text('Start Sleep'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _startEntry('feed'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFF9D7F),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              icon: const Icon(Icons.local_dining_rounded),
                              label: const Text('Feed'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _showNappyChangeDialog(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFFA07F),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              icon: const Icon(Icons.cleaning_services),
                              label: const Text('Log Nappy Change'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              // Timeline
              if (todayEntries.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Column(
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Timeline',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...todayEntries
                          .asMap()
                          .entries
                          .map((e) => _TimelineEntry(
                                entry: e.value,
                                isLast: e.key == todayEntries.length - 1,
                                typeIcon: _typeIcons[e.value.type]!,
                                typeColor: _typeColors[e.value.type]!,
                                onTap: () => _showEntryDetails(e.value),
                              ))
                          ,
                    ],
                  ),
                ),
              if (todayEntries.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 64,
                        color: Colors.grey.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No entries for this day',
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.grey.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _ActiveEntryBanner extends StatelessWidget {
  final SleepEntry entry;
  final VoidCallback onEnd;

  const _ActiveEntryBanner({
    required this.entry,
    required this.onEnd,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: entry.type == 'sleep'
              ? const Color(0xFF9D7FFF).withValues(alpha: 0.2)
              : const Color(0xFFFF9D7F).withValues(alpha: 0.2),
          border: Border.all(
            color: entry.type == 'sleep'
                ? const Color(0xFF9D7FFF)
                : const Color(0xFFFF9D7F),
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              entry.type == 'sleep'
                  ? Icons.nights_stay
                  : Icons.local_dining_rounded,
              color: entry.type == 'sleep'
                  ? const Color(0xFF9D7FFF)
                  : const Color(0xFFFF9D7F),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.type == 'sleep' ? '😴 Baby is sleeping' : '🍼 Feeding',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  StreamBuilder(
                    stream: Stream.periodic(const Duration(seconds: 1)),
                    builder: (context, snapshot) {
                      final duration = DateTime.now().difference(entry.startTime);
                      return Text(
                        '${duration.inHours}h ${(duration.inMinutes % 60)}m',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.withValues(alpha: 0.7),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: onEnd,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                backgroundColor: Colors.red.withValues(alpha: 0.3),
              ),
              child: const Text('End', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineEntry extends StatelessWidget {
  final SleepEntry entry;
  final bool isLast;
  final IconData typeIcon;
  final Color typeColor;
  final VoidCallback onTap;

  const _TimelineEntry({
    required this.entry,
    required this.isLast,
    required this.typeIcon,
    required this.typeColor,
    required this.onTap,
  });

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            Column(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: typeColor.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(typeIcon, color: typeColor, size: 24),
                ),
                if (!isLast)
                  Container(
                    width: 2,
                    height: 32,
                    color: typeColor.withValues(alpha: 0.3),
                  ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.1),
                  border: Border.all(color: typeColor.withValues(alpha: 0.3)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          entry.type == 'sleep' ? '😴 Sleep' : '🍼 Feed',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: typeColor,
                          ),
                        ),
                        if (entry.isCompleted)
                          Text(
                            '${entry.calculatedDuration ~/ 60}m',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.withValues(alpha: 0.7),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatTime(entry.startTime)} - ${entry.endTime != null ? _formatTime(entry.endTime!) : 'ongoing'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.withValues(alpha: 0.7),
                      ),
                    ),
                    if (entry.notes != null && entry.notes!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        entry.notes!,
                        style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.grey.withValues(alpha: 0.7),
              fontSize: 12,
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
