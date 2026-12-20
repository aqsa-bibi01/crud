import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'courses_page.dart';
import 'firebase_options.dart';
import 'firestore_rest.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    // Friendly screen instead of a red crash if Firebase is not set up yet.
    runApp(SetupErrorApp(error: e.toString()));
    return;
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Student Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        scaffoldBackgroundColor: const Color(0xFFF5F6FA),
        appBarTheme: const AppBarTheme(centerTitle: false),
      ),
      home: const StudentsPage(),
    );
  }
}

class SetupErrorApp extends StatelessWidget {
  final String error;
  const SetupErrorApp({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        appBar: AppBar(title: const Text('Firebase setup needed')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.cloud_off, size: 56, color: Colors.orange),
              const SizedBox(height: 16),
              const Text(
                'The app could not connect to Firebase.',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Run "flutterfire configure" inside the lab_app folder, '
                'then restart the app. See README.md, Part 4.',
              ),
              const SizedBox(height: 16),
              Text(error, style: const TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================= Main screen =======================

class StudentsPage extends StatefulWidget {
  const StudentsPage({super.key});

  @override
  State<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends State<StudentsPage> {
  final _students = FirebaseFirestore.instance.collection('students');

  // Created once, so the live connection is not recreated on every rebuild.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream =
      _students.orderBy('name').snapshots();

  String _query = '';
  int _semesterFilter = 0; // 0 = all semesters

  void _msg(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
      );
  }

  // CREATE (doc == null) or UPDATE (doc given) both use the same form.
  void _openForm([QueryDocumentSnapshot<Map<String, dynamic>>? doc]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          StudentForm(collection: _students, doc: doc, onMessage: _msg),
    );
  }

  // DELETE with confirmation dialog (Lab Task 5)
  Future<void> _confirmDelete(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final name = '${doc.data()['name'] ?? 'this student'}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete student?'),
        content: Text('"$name" will be removed permanently.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _students.doc(doc.id).delete();
      if (mounted) _msg('Deleted $name');
    } catch (e) {
      if (mounted) _msg('Error: $e');
    }
  }

  // REST API test (Part 8)
  Future<void> _testRest() async {
    try {
      final list = await getStudentsRest();
      debugPrint(list.toString());
      if (mounted) _msg('REST returned ${list.length} students');
    } catch (e) {
      if (mounted) _msg('REST error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        final q = _query.trim().toLowerCase();

        // Search box (Task 3) + semester filter (Task 4), done in Dart.
        final filtered = docs.where((d) {
          final s = d.data();
          final textOk = q.isEmpty ||
              '${s['name'] ?? ''}'.toLowerCase().contains(q) ||
              '${s['email'] ?? ''}'.toLowerCase().contains(q);
          final semOk = _semesterFilter == 0 || s['semester'] == _semesterFilter;
          return textOk && semOk;
        }).toList();

        return Scaffold(
          appBar: AppBar(
            // Task 1: document count in the title
            title: Text(
                snapshot.hasData ? 'Students (${docs.length})' : 'Students'),
            actions: [
              IconButton(
                tooltip: 'Courses',
                icon: const Icon(Icons.menu_book_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CoursesPage()),
                ),
              ),
              IconButton(
                tooltip: 'Test REST API',
                icon: const Icon(Icons.cloud_download_outlined),
                onPressed: _testRest,
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openForm(),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Add student'),
          ),
          body: Column(
            children: [
              _buildFilters(),
              Expanded(child: _buildList(snapshot, docs.length, filtered)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search name or email',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: DropdownButton<int>(
              value: _semesterFilter,
              underline: const SizedBox.shrink(),
              items: [
                const DropdownMenuItem(value: 0, child: Text('All')),
                for (var i = 1; i <= 8; i++)
                  DropdownMenuItem(value: i, child: Text('Sem $i')),
              ],
              onChanged: (v) => setState(() => _semesterFilter = v ?? 0),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
    int total,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> filtered,
  ) {
    if (snapshot.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Error: ${snapshot.error}\n\nIf this says permission-denied, '
            'publish the Firestore rules from README Part 2.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (!snapshot.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    if (total == 0) {
      return const _EmptyState(
        icon: Icons.group_outlined,
        text: 'No students yet.\nTap "Add student" to create one.',
      );
    }
    if (filtered.isEmpty) {
      return const _EmptyState(
        icon: Icons.search_off,
        text: 'No student matches your search or filter.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) => _StudentCard(
        doc: filtered[i],
        onEdit: () => _openForm(filtered[i]),
        onDelete: () => _confirmDelete(filtered[i]),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const _EmptyState({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: Colors.grey),
          const SizedBox(height: 12),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _StudentCard({
    required this.doc,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final s = doc.data();
    final name = '${s['name'] ?? ''}';
    final email = '${s['email'] ?? ''}';
    final dept = '${s['department'] ?? ''}';
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Text(
                name.isEmpty ? '?' : name[0].toUpperCase(),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  if (email.isNotEmpty)
                    Text(email,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _Pill(
                          icon: Icons.school_outlined,
                          label: 'Semester ${s['semester'] ?? '-'}'),
                      if (dept.isNotEmpty)
                        _Pill(icon: Icons.apartment_outlined, label: dept),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: onEdit,
                ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Pill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.onSecondaryContainer),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 12, color: scheme.onSecondaryContainer)),
        ],
      ),
    );
  }
}

// ======================= Add / Edit form =======================

class StudentForm extends StatefulWidget {
  final CollectionReference<Map<String, dynamic>> collection;
  final QueryDocumentSnapshot<Map<String, dynamic>>? doc; // null = adding
  final void Function(String) onMessage;

  const StudentForm({
    super.key,
    required this.collection,
    required this.doc,
    required this.onMessage,
  });

  @override
  State<StudentForm> createState() => _StudentFormState();
}

class _StudentFormState extends State<StudentForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _semester;
  late final TextEditingController _department;
  bool _saving = false;

  bool get _isEditing => widget.doc != null;

  @override
  void initState() {
    super.initState();
    final s = widget.doc?.data() ?? {};
    _name = TextEditingController(text: '${s['name'] ?? ''}');
    _email = TextEditingController(text: '${s['email'] ?? ''}');
    _semester = TextEditingController(text: s['semester']?.toString() ?? '');
    _department = TextEditingController(text: '${s['department'] ?? ''}');
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _semester.dispose();
    _department.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final data = <String, dynamic>{
      'name': _name.text.trim(),
      'email': _email.text.trim(),
      'semester': int.tryParse(_semester.text.trim()),
      'department': _department.text.trim(),
    };

    try {
      if (_isEditing) {
        await widget.collection.doc(widget.doc!.id).update(data); // UPDATE
      } else {
        await widget.collection.add({
          ...data,
          'createdAt': FieldValue.serverTimestamp(),
        }); // CREATE
      }
      if (!mounted) return;
      Navigator.pop(context);
      widget.onMessage(_isEditing ? 'Student updated' : 'Student added');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onMessage('Error: $e');
    }
  }

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEditing ? 'Edit student' : 'New student',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: _dec('Name', Icons.person_outline),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Name is required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: _dec('Email', Icons.email_outlined),
              validator: (v) {
                final t = v?.trim() ?? '';
                if (t.isEmpty) return null;
                return (t.contains('@') && t.contains('.'))
                    ? null
                    : 'Enter a valid email';
              },
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _semester,
                    keyboardType: TextInputType.number,
                    decoration: _dec('Semester', Icons.numbers),
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      if (t.isEmpty) return null;
                      final n = int.tryParse(t);
                      return (n == null || n < 1 || n > 12)
                          ? 'Use 1 to 12'
                          : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _department,
                    textCapitalization: TextCapitalization.words,
                    decoration: _dec('Department', Icons.apartment_outlined),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_isEditing ? 'Update' : 'Add'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
