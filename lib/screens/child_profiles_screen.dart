import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';import '../models/child.dart';
import '../models/family.dart';

class ChildProfilesScreen extends StatefulWidget {
  const ChildProfilesScreen({super.key});

  @override
  State<ChildProfilesScreen> createState() => _ChildProfilesScreenState();
}

class _ChildProfilesScreenState extends State<ChildProfilesScreen> {
  late Future<List<Child>> _childrenFuture;

  @override
  void initState() {
    super.initState();
    _childrenFuture = _fetchChildren();
  }

  Future<List<Child>> _fetchChildren() async {
    try {
      // Properly wait for Firebase auth state to be ready
      User? user = FirebaseAuth.instance.currentUser;
      user ??= await FirebaseAuth.instance.authStateChanges().first;
      if (user == null) {
        // Try signing in anonymously ourselves
        try {
          final cred = await FirebaseAuth.instance.signInAnonymously();
          user = cred.user;
        } catch (e) {
          debugPrint('⚠️ Re-auth failed: $e');
        }
      }

      final userId = user?.uid;
      if (userId == null) {
        throw Exception(
          'Could not authenticate. Please check your internet connection and try again.'
        );
      }

      debugPrint('✅ Child profiles: authenticated as $userId');

      // Get user's family
      final familySnap = await FirebaseFirestore.instance
          .collection('families')
          .where('memberIds', arrayContains: userId)
          .limit(1)
          .get();

      if (familySnap.docs.isEmpty) {
        throw Exception(
          'No family found.\n\nGo to Settings → "Family & Partners" and tap "Create Family Code" first.'
        );
      }

      final familyDoc = familySnap.docs.first;
      final family = Family.fromJson(familyDoc.id, familyDoc.data());

      if (family.childrenIds.isEmpty) return [];

      final children = <Child>[];
      for (final childId in family.childrenIds) {
        final childSnap = await FirebaseFirestore.instance
            .collection('children')
            .doc(childId)
            .get();
        if (childSnap.exists) {
          children.add(Child.fromJson(childSnap.data()!));
        }
      }

      return children;
    } catch (e) {
      debugPrint('Error fetching children: $e');
      rethrow;
    }
  }

  void _showAddChildDialog() {
    showDialog(
      context: context,
      builder: (context) => const _AddChildDialog(),
    ).then((result) {
      if (result == true) {
        setState(() {
          _childrenFuture = _fetchChildren();
        });
      }
    });
  }

  void _showEditChildDialog(Child child) {
    showDialog(
      context: context,
      builder: (context) => _EditChildDialog(child: child),
    ).then((result) {
      if (result == true) {
        setState(() {
          _childrenFuture = _fetchChildren();
        });
      }
    });
  }

  Future<void> _deleteChild(Child child) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Child Profile'),
        content: Text('Remove ${child.name} from the app? You can\'t undo this.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await FirebaseFirestore.instance
            .collection('children')
            .doc(child.id)
            .update({'isActive': false});

        // Remove from family's childrenIds
        final userId = FirebaseAuth.instance.currentUser?.uid;
        if (userId != null) {
          final familySnap = await FirebaseFirestore.instance
              .collection('families')
              .where('memberIds', arrayContains: userId)
              .limit(1)
              .get();

          if (familySnap.docs.isNotEmpty) {
            final familyDoc = familySnap.docs.first;
            final family = Family.fromJson(familyDoc.id, familyDoc.data());
            final updatedChildren =
                family.childrenIds.where((id) => id != child.id).toList();

            await familyDoc.reference.update({'childrenIds': updatedChildren});
          }
        }

        if (mounted) {
          setState(() {
            _childrenFuture = _fetchChildren();
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${child.name} removed')),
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
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Child Profiles'),
        elevation: 0,
      ),
      body: FutureBuilder<List<Child>>(
        future: _childrenFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            final errorMsg = snapshot.error.toString().replaceFirst('Exception: ', '');
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Colors.red,
                      size: 48,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      errorMsg,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16, color: Colors.white),
                    ),
                    const SizedBox(height: 24),
                    if (errorMsg.contains('family'))
                      ElevatedButton(
                        onPressed: () => Navigator.pushNamed(context, '/settings'),
                        child: const Text('Go to Settings'),
                      ),
                    if (!errorMsg.contains('family'))
                      ElevatedButton(
                        onPressed: () {
                          setState(() {
                            _childrenFuture = _fetchChildren();
                          });
                        },
                        child: const Text('Retry'),
                      ),
                  ],
                ),
              ),
            );
          }

          final children = snapshot.data ?? [];

          if (children.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'No children yet',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _showAddChildDialog,
                    icon: const Icon(Icons.add),
                    label: const Text('Add First Child'),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: children.length + 1,
            itemBuilder: (context, index) {
              if (index == children.length) {
                return Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: ElevatedButton.icon(
                    onPressed: _showAddChildDialog,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Another Child'),
                  ),
                );
              }

              final child = children[index];
              final ageInDays = child.ageInDays;
              final ageInMonths = child.ageInMonths;

              String ageDisplay;
              if (ageInDays < 7) {
                ageDisplay = '$ageInDays day${ageInDays != 1 ? 's' : ''} old';
              } else if (ageInMonths < 1) {
                final weeks = (ageInDays / 7).toStringAsFixed(1);
                ageDisplay = '$weeks weeks old';
              } else {
                ageDisplay = '$ageInMonths month${ageInMonths != 1 ? 's' : ''} old';
              }

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(child.name[0].toUpperCase()),
                  ),
                  title: Text(child.name),
                  subtitle: Text(ageDisplay),
                  trailing: PopupMenuButton(
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        child: const Text('Edit'),
                        onTap: () => _showEditChildDialog(child),
                      ),
                      PopupMenuItem(
                        child: const Text('Delete', style: TextStyle(color: Colors.red)),
                        onTap: () => _deleteChild(child),
                      ),
                    ],
                  ),
                  onTap: () => _showEditChildDialog(child),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _AddChildDialog extends StatefulWidget {
  const _AddChildDialog();

  @override
  State<_AddChildDialog> createState() => __AddChildDialogState();
}

class __AddChildDialogState extends State<_AddChildDialog> {
  final _nameController = TextEditingController();
  final _dobController = TextEditingController();
  String? _selectedGender;
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _dobController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      setState(() {
        _dobController.text =
            '${picked.day}/${picked.month}/${picked.year}';
      });
    }
  }

  Future<void> _addChild() async {
    if (_nameController.text.isEmpty || _dobController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId == null) throw Exception('Not authenticated');

      // Get user's family
      final familySnap = await FirebaseFirestore.instance
          .collection('families')
          .where('memberIds', arrayContains: userId)
          .limit(1)
          .get();

      if (familySnap.docs.isEmpty) {
        throw Exception('No family found. Create a family code in Settings first.');
      }

      final familyDoc = familySnap.docs.first;
      final familyId = familyDoc.id;

      // Parse DOB
      final dobParts = _dobController.text.split('/');
      if (dobParts.length != 3) {
        throw Exception('Invalid date format. Use DD/MM/YYYY');
      }

      final dob = DateTime(
        int.parse(dobParts[2]),
        int.parse(dobParts[1]),
        int.parse(dobParts[0]),
      );

      // Create child document
      final childId = const Uuid().v4();
      final child = Child(
        id: childId,
        familyId: familyId,
        name: _nameController.text,
        dateOfBirth: dob,
        gender: _selectedGender,
        createdAt: DateTime.now(),
      );

      await FirebaseFirestore.instance
          .collection('children')
          .doc(childId)
          .set(child.toJson());

      // Add childId to family
      final family = Family.fromJson(familyId, familyDoc.data());
      final updatedChildren = [...family.childrenIds, childId];
      await familyDoc.reference.update({'childrenIds': updatedChildren});

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${_nameController.text} added!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Child Profile'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Child\'s Name',
                hintText: 'e.g., Emma',
              ),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: _selectDate,
              child: AbsorbPointer(
                child: TextField(
                  controller: _dobController,
                  decoration: const InputDecoration(
                    labelText: 'Date of Birth',
                    hintText: 'DD/MM/YYYY',
                    suffixIcon: Icon(Icons.calendar_today),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _selectedGender,
              decoration: const InputDecoration(labelText: 'Gender (Optional)'),
              items: const [
                DropdownMenuItem(value: 'male', child: Text('Male')),
                DropdownMenuItem(value: 'female', child: Text('Female')),
                DropdownMenuItem(value: 'other', child: Text('Other')),
              ],
              onChanged: (value) => setState(() => _selectedGender = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _addChild,
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Add'),
        ),
      ],
    );
  }
}

class _EditChildDialog extends StatefulWidget {
  final Child child;

  const _EditChildDialog({required this.child});

  @override
  State<_EditChildDialog> createState() => __EditChildDialogState();
}

class __EditChildDialogState extends State<_EditChildDialog> {
  late TextEditingController _nameController;
  late TextEditingController _dobController;
  String? _selectedGender;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.child.name);
    _dobController = TextEditingController(
      text: '${widget.child.dateOfBirth.day}/${widget.child.dateOfBirth.month}/${widget.child.dateOfBirth.year}',
    );
    _selectedGender = widget.child.gender;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _dobController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.child.dateOfBirth,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      setState(() {
        _dobController.text =
            '${picked.day}/${picked.month}/${picked.year}';
      });
    }
  }

  Future<void> _updateChild() async {
    if (_nameController.text.isEmpty || _dobController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Parse DOB
      final dobParts = _dobController.text.split('/');
      final dob = DateTime(
        int.parse(dobParts[2]),
        int.parse(dobParts[1]),
        int.parse(dobParts[0]),
      );

      final updatedChild = widget.child.copyWith(
        name: _nameController.text,
        dateOfBirth: dob,
        gender: _selectedGender,
      );

      await FirebaseFirestore.instance
          .collection('children')
          .doc(widget.child.id)
          .update(updatedChild.toJson());

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Updated!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Child Profile'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Child\'s Name'),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: _selectDate,
              child: AbsorbPointer(
                child: TextField(
                  controller: _dobController,
                  decoration: const InputDecoration(
                    labelText: 'Date of Birth',
                    hintText: 'DD/MM/YYYY',
                    suffixIcon: Icon(Icons.calendar_today),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _selectedGender,
              decoration: const InputDecoration(labelText: 'Gender (Optional)'),
              items: const [
                DropdownMenuItem(value: null, child: Text('Not specified')),
                DropdownMenuItem(value: 'male', child: Text('Male')),
                DropdownMenuItem(value: 'female', child: Text('Female')),
                DropdownMenuItem(value: 'other', child: Text('Other')),
              ],
              onChanged: (value) => setState(() => _selectedGender = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _updateChild,
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}
