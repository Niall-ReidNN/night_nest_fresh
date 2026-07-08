import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import '../models/nappy_change.dart';
import '../services/notion_service.dart';

class NappyChangeScreen extends StatefulWidget {
  const NappyChangeScreen({super.key});

  @override
  State<NappyChangeScreen> createState() => _NappyChangeScreenState();
}

class _NappyChangeScreenState extends State<NappyChangeScreen> {
  final List<NappyChange> _changes = [];
  DateTime _selectedDate = DateTime.now();
  final _notesController = TextEditingController();
  final List<String> _selectedTypes = [];
  String? _familyCode; // Family code if user is in a family

  final Map<String, Color> _typeColors = {
    'wet': const Color(0xFF87CEEB),
    'bowel': const Color(0xFFD4AF37),
    'other': const Color(0xFFA9A9A9),
  };

  @override
  void initState() {
    super.initState();
    _loadChanges();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadChanges() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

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

      final collection = _familyCode != null
          ? FirebaseFirestore.instance
              .collection('families')
              .doc(_familyCode)
              .collection('nappy_changes')
          : FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .collection('nappy_changes');

      final querySnapshot = await collection
          .orderBy('timestamp', descending: true)
          .get();

      setState(() {
        _changes.clear();
        for (var doc in querySnapshot.docs) {
          _changes.add(NappyChange.fromJson(doc.data()));
        }
      });
    } catch (e) {
      debugPrint('Error loading nappy changes: $e');
    }
  }

  Future<void> _logChange() async {
    if (_selectedTypes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one type')),
      );
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final change = NappyChange(
      id: const Uuid().v4(),
      timestamp: DateTime.now(),
      types: _selectedTypes,
      notes: _notesController.text.isEmpty ? null : _notesController.text,
      createdAt: DateTime.now(),
      loggedBy: user.uid,
    );

    try {
      final changeData = change.toJson();
      changeData['loggedBy'] = user.uid; // Ensure loggedBy is set
      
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
      // Fire-and-forget Notion sync
      NotionService().addNappyChange(change).ignore();

      _selectedTypes.clear();
      _notesController.clear();
      await _loadChanges();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ Nappy change logged')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  List<NappyChange> _getChangesForDate(DateTime date) {
    return _changes.where((change) {
      return change.timestamp.year == date.year &&
          change.timestamp.month == date.month &&
          change.timestamp.day == date.day;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final todaysChanges = _getChangesForDate(_selectedDate);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nappy Changes'),
        elevation: 0,
        backgroundColor: const Color(0xFF003A3F),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Date selector
            Card(
              color: const Color(0xFF003A3F),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_left),
                      onPressed: () => setState(() =>
                          _selectedDate = _selectedDate.subtract(const Duration(days: 1))),
                    ),
                    Text(
                      '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      icon: const Icon(Icons.arrow_right),
                      onPressed: () => setState(
                          () => _selectedDate = _selectedDate.add(const Duration(days: 1))),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Type selector
            const Text(
              'Type of Change',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              children: NappyChange.availableTypes.map((type) {
                final isSelected = _selectedTypes.contains(type);
                return FilterChip(
                  label: Text(type.toUpperCase()),
                  selected: isSelected,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedTypes.add(type);
                      } else {
                        _selectedTypes.remove(type);
                      }
                    });
                  },
                  backgroundColor: _typeColors[type]?.withValues(alpha: 0.3),
                  selectedColor: _typeColors[type],
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.black : Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Notes
            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Add notes (optional)',
                filled: true,
                fillColor: const Color(0xFF003A3F),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFF00E6A8)),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Log button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _logChange,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E6A8),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: const Text('Log Change', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 30),

            // Today's timeline
            const Text(
              'Today\'s Timeline',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (todaysChanges.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text('No changes logged yet today'),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: todaysChanges.length,
                itemBuilder: (context, index) {
                  final change = todaysChanges[index];
                  final hour = change.timestamp.hour.toString().padLeft(2, '0');
                  final minute = change.timestamp.minute.toString().padLeft(2, '0');

                  return Card(
                    color: const Color(0xFF003A3F),
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '$hour:$minute',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Wrap(
                                spacing: 8,
                                children: change.types.map((type) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _typeColors[type],
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      type.toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                          if (change.notes != null && change.notes!.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              change.notes!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
