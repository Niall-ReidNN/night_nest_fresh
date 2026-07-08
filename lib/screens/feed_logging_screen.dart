import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/feed_entry.dart';
import '../utils/input_validator.dart';
import '../services/notion_service.dart';

class FeedLoggingScreen extends StatefulWidget {
  const FeedLoggingScreen({super.key});

  @override
  State<FeedLoggingScreen> createState() => _FeedLoggingScreenState();
}

class _FeedLoggingScreenState extends State<FeedLoggingScreen> {
  final List<FeedEntry> _feeds = [];
  StreamSubscription? _feedsSubscription;
  DateTime _selectedDate = DateTime.now();
  bool _isLoading = false;
  String? _familyCode; // Family code if user is in a family

  final Map<String, Color> _typeColors = {
    'breast': const Color(0xFFFFB4A2),
    'bottle': const Color(0xFFFFD9B0),
    'expressed': const Color(0xFFFFF0B4),
    'formula': const Color(0xFFE0BBE4),
    'tube': const Color(0xFFD4F1D4),
  };

  @override
  void initState() {
    super.initState();
    _loadFeeds();
  }

  @override
  void dispose() {
    _feedsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadFeeds() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      try {
        // First, check if user is in a family
        final familyQuerySnapshot = await FirebaseFirestore.instance
            .collection('families')
            .where('memberIds', arrayContains: user.uid)
            .limit(1)
            .get();

        if (familyQuerySnapshot.docs.isNotEmpty) {
          setState(() {
            _familyCode = familyQuerySnapshot.docs.first['code'] as String?;
          });
        }

        _feedsSubscription?.cancel();
        
        final feedsQuery = _familyCode != null
            ? FirebaseFirestore.instance
                .collection('families')
                .doc(_familyCode)
                .collection('feeds')
            : FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .collection('feeds');

        _feedsSubscription = feedsQuery
            .orderBy('timestamp', descending: true)
            .limit(100)
            .snapshots()
            .listen((snapshot) {
              setState(() {
                _feeds.clear();
                for (var doc in snapshot.docs) {
                  final data = doc.data();
                  final feed = FeedEntry.fromJson(data);
                  _feeds.add(feed);
                }
                _feeds.sort((a, b) => b.timestamp.compareTo(a.timestamp));
              });
            });
        return;
      } catch (e) {
        debugPrint('Error loading from Firestore: $e');
      }
    }

    await _loadFeedsFromLocalStorage();
  }

  Future<void> _loadFeedsFromLocalStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('feed_entries_v1');
    if (raw == null) {
      if (kDebugMode) {
        debugPrint('[FEEDS] No local entries found');
      }
      return;
    }

    try {
      final decoded = json.decode(raw);
      if (decoded is! List<dynamic>) {
        debugPrint('[FEEDS] Feed data is not a list, skipping');
        return;
      }
      
      final list = decoded;
      if (kDebugMode) {
        debugPrint('[FEEDS] Loaded ${list.length} entries from local storage');
      }
      
      setState(() {
        _feeds.clear();
        for (final item in list) {
          try {
            if (item is Map<String, dynamic>) {
              final feed = FeedEntry.fromJson(item);
              _feeds.add(feed);
            }
          } catch (itemError) {
            if (kDebugMode) {
              debugPrint('[FEEDS] Skipped invalid entry: $itemError');
            }
          }
        }
        _feeds.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      });
    } catch (e) {
      debugPrint('[FEEDS] Error decoding local entries: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load feed data: $e'),
            backgroundColor: Colors.red.shade600,
          )
        );
      }
    }
  }

  Future<void> _saveFeedToLocalStorage(FeedEntry feed) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('feed_entries_v1');
    
    try {
      final list = raw != null 
        ? (json.decode(raw) is List<dynamic> ? List.from(json.decode(raw) as List<dynamic>) : [])
        : [];

      list.add(feed.toJson());
      await prefs.setString('feed_entries_v1', json.encode(list));
      if (kDebugMode) {
        debugPrint('[FEEDS] Saved feed to local storage');
      }
    } catch (e) {
      debugPrint('[FEEDS] Error saving feed to local storage: $e');
    }
  }

  Future<void> _saveFeedToFirestore(FeedEntry feed) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final feedData = feed.toJson();
      feedData['loggedBy'] = user.uid; // Ensure loggedBy is set to user UID
      
      final collection = _familyCode != null
          ? FirebaseFirestore.instance
              .collection('families')
              .doc(_familyCode)
              .collection('feeds')
          : FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .collection('feeds');
      
      await collection.doc(feed.id).set(feedData);
      debugPrint('[FEEDS] Saved feed to Firestore');
    } catch (e) {
      debugPrint('[FEEDS] Error saving to Firestore: $e');
      rethrow;
    }
  }

  Future<void> _createFeed({
    required String type,
    required String? amount,
    required String? notes,
  }) async {
    // Validate input
    if (!InputValidator.isValidAmount(amount)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invalid amount format'),
            backgroundColor: Color(0xFFFF6B6B),
          ),
        );
      }
      return;
    }

    if (!InputValidator.isValidNote(notes)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Notes contain invalid characters'),
            backgroundColor: Color(0xFFFF6B6B),
          ),
        );
      }
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      final feed = FeedEntry(
        id: const Uuid().v4(),
        timestamp: DateTime.now(),
        type: type,
        amount: InputValidator.sanitize(amount ?? ''),
        notes: InputValidator.sanitize(notes ?? ''),
        loggedBy: user?.uid,
        createdAt: DateTime.now(),
      );

      await _saveFeedToLocalStorage(feed);
      await _saveFeedToFirestore(feed);
      // Fire-and-forget Notion sync
      NotionService().addFeedEntry(feed).ignore();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✓ Feed logged at ${feed.displayTime}'),
            duration: const Duration(seconds: 2),
            backgroundColor: Colors.green.shade600,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving feed: $e'),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  List<FeedEntry> get _feedsForSelectedDate {
    return _feeds
        .where((feed) =>
            feed.timestamp.year == _selectedDate.year &&
            feed.timestamp.month == _selectedDate.month &&
            feed.timestamp.day == _selectedDate.day)
        .toList();
  }

  void _showLogFeedModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _LogFeedModal(
        onSave: _createFeed,
        isLoading: _isLoading,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Feed Tracking'),
        centerTitle: true,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Date navigation
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () {
                    setState(() {
                      _selectedDate =
                          _selectedDate.subtract(const Duration(days: 1));
                    });
                  },
                ),
                Column(
                  children: [
                    Text(
                      _formatDate(_selectedDate),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _formatDayOfWeek(_selectedDate),
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _selectedDate.isBefore(DateTime.now())
                      ? () {
                          setState(() {
                            _selectedDate =
                                _selectedDate.add(const Duration(days: 1));
                          });
                        }
                      : null,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Feeds list
          Expanded(
            child: _feedsForSelectedDate.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.local_dining_rounded,
                          size: 64,
                          color: Colors.grey.shade300,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No feeds logged yet',
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap the button below to start',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _feedsForSelectedDate.length,
                    itemBuilder: (context, index) {
                      final feed = _feedsForSelectedDate[index];
                      return _FeedCard(
                        feed: feed,
                        color: _typeColors[feed.type] ??
                            const Color(0xFFE8D4F8),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showLogFeedModal,
        backgroundColor: const Color(0xFFFF9D7F),
        child: const Icon(Icons.add),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  String _formatDayOfWeek(DateTime date) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[date.weekday - 1];
  }
}

class _LogFeedModal extends StatefulWidget {
  final Function(
      {required String type, required String? amount, required String? notes})
      onSave;
  final bool isLoading;

  const _LogFeedModal({
    required this.onSave,
    required this.isLoading,
  });

  @override
  State<_LogFeedModal> createState() => __LogFeedModalState();
}

class __LogFeedModalState extends State<_LogFeedModal> {
  String? _selectedType;
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _handleSave() {
    if (_selectedType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a feed type')),
      );
      return;
    }

    widget.onSave(
      type: _selectedType!,
      amount: _amountController.text.trim().isEmpty
          ? null
          : _amountController.text.trim(),
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
    );

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        left: 20,
        right: 20,
        top: 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'How did this feed go?',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 24),
          // Feed type selection
          const Text(
            'Type of feed',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: FeedEntry.availableTypes.map((type) {
              final isSelected = _selectedType == type;
              return FilterChip(
                label: Text(FeedEntry.typeLabels[type] ?? type),
                selected: isSelected,
                onSelected: (selected) {
                  setState(() {
                    _selectedType = selected ? type : null;
                  });
                },
                backgroundColor: Colors.grey.shade100,
                selectedColor: const Color(0xFFFF9D7F),
                labelStyle: TextStyle(
                  color: isSelected ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.w500,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          // Amount field
          const Text(
            'Amount (optional)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _selectedType == 'breast'
                ? 'e.g. "both sides", "right 10min"'
                : _selectedType == 'bottle' || _selectedType == 'expressed'
                    ? 'e.g. "60ml", "90ml"'
                    : 'e.g. "30ml", "full feed"',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _amountController,
            decoration: InputDecoration(
              hintText: 'Amount',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
          ),
          const SizedBox(height: 20),
          // Notes field
          const Text(
            'Notes (optional)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notesController,
            maxLines: 3,
            decoration: InputDecoration(
              hintText:
                  'e.g. "Baby was sleepy", "Struggled to latch", "Nurse assisted"',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
          ),
          const SizedBox(height: 24),
          // Save button
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: widget.isLoading ? null : _handleSave,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF9D7F),
                disabledBackgroundColor: Colors.grey.shade300,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: widget.isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text(
                      'Log Feed',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedCard extends StatelessWidget {
  final FeedEntry feed;
  final Color color;

  const _FeedCard({
    required this.feed,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Time and type
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  feed.displayTime,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    feed.displayType,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
            // Amount
            if (feed.displayAmount.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                feed.displayAmount,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            // Notes
            if (feed.notes != null && feed.notes!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                feed.notes!,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
