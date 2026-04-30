/// ============================================================
/// Task 2: Flutter Local Storage with SQLite
/// Features: CRUD operations, form validation, search, stats
/// ============================================================

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path_pkg;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DatabaseHelper.instance.database; // warm up DB
  runApp(const LocalStorageApp());
}

// ── App Root ────────────────────────────────────────────────
class LocalStorageApp extends StatelessWidget {
  const LocalStorageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Student Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF43CEA2),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF43CEA2),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: const StudentListScreen(),
    );
  }
}

// ── Data Model ───────────────────────────────────────────────
/// Represents a student record stored in SQLite.
class Student {
  final int? id;
  final String name;
  final String email;
  final String course;
  final double gpa;
  final DateTime createdAt;

  const Student({
    this.id,
    required this.name,
    required this.email,
    required this.course,
    required this.gpa,
    required this.createdAt,
  });

  /// Converts this object into a map for SQLite insertion.
  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'email': email,
    'course': course,
    'gpa': gpa,
    'created_at': createdAt.toIso8601String(),
  };

  /// Creates a [Student] from a SQLite row map.
  factory Student.fromMap(Map<String, dynamic> m) => Student(
    id: m['id'] as int?,
    name: m['name'] as String,
    email: m['email'] as String,
    course: m['course'] as String,
    gpa: (m['gpa'] as num).toDouble(),
    createdAt: DateTime.parse(m['created_at'] as String),
  );

  /// Returns a copy with optional updated fields (used for update operations).
  Student copyWith({
    int? id,
    String? name,
    String? email,
    String? course,
    double? gpa,
    DateTime? createdAt,
  }) =>
      Student(
        id: id ?? this.id,
        name: name ?? this.name,
        email: email ?? this.email,
        course: course ?? this.course,
        gpa: gpa ?? this.gpa,
        createdAt: createdAt ?? this.createdAt,
      );
}

// ── Database Helper (Singleton) ───────────────────────────────
/// Manages the SQLite database lifecycle and CRUD operations.
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static const _dbName = 'student_manager.db';
  static const _tableName = 'students';
  static const _dbVersion = 1;

  Database? _db;

  /// Lazily initialises and returns the database instance.
  Future<Database> get database async {
    _db ??= await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final fullPath = path_pkg.join(dbPath, _dbName);
    return openDatabase(fullPath, version: _dbVersion, onCreate: _onCreate);
  }

  /// Creates the students table on first launch.
  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $_tableName (
        id        INTEGER PRIMARY KEY AUTOINCREMENT,
        name      TEXT    NOT NULL,
        email     TEXT    NOT NULL UNIQUE,
        course    TEXT    NOT NULL,
        gpa       REAL    NOT NULL,
        created_at TEXT   NOT NULL
      )
    ''');
  }

  // ── CRUD Operations ─────────────────────────────────────

  /// Inserts a new student. Returns the new row ID.
  Future<int> insert(Student s) async {
    final db = await database;
    return db.insert(_tableName, s.toMap(),
        conflictAlgorithm: ConflictAlgorithm.abort);
  }

  /// Returns all students, optionally filtered by [query].
  Future<List<Student>> getAll({String query = ''}) async {
    final db = await database;
    List<Map<String, dynamic>> rows;
    if (query.isEmpty) {
      rows = await db.query(_tableName, orderBy: 'id DESC');
    } else {
      rows = await db.query(
        _tableName,
        where: 'name LIKE ? OR email LIKE ? OR course LIKE ?',
        whereArgs: ['%$query%', '%$query%', '%$query%'],
        orderBy: 'id DESC',
      );
    }
    return rows.map(Student.fromMap).toList();
  }

  /// Updates an existing student by ID. Returns rows affected.
  Future<int> update(Student s) async {
    final db = await database;
    return db.update(_tableName, s.toMap(),
        where: 'id = ?', whereArgs: [s.id]);
  }

  /// Deletes a student by ID. Returns rows affected.
  Future<int> delete(int id) async {
    final db = await database;
    return db.delete(_tableName, where: 'id = ?', whereArgs: [id]);
  }

  /// Returns aggregate stats: total, average GPA, top course.
  Future<Map<String, dynamic>> getStats() async {
    final db = await database;
    final countRes =
    await db.rawQuery('SELECT COUNT(*) as cnt, AVG(gpa) as avg FROM $_tableName');
    final courseRes = await db.rawQuery(
        'SELECT course, COUNT(*) as cnt FROM $_tableName GROUP BY course ORDER BY cnt DESC LIMIT 1');
    return {
      'total': (countRes.first['cnt'] as int?) ?? 0,
      'avgGpa': (countRes.first['avg'] as double?) ?? 0.0,
      'topCourse': courseRes.isNotEmpty ? courseRes.first['course'] : 'N/A',
    };
  }
}

// ── Validation Helpers ───────────────────────────────────────
String? validateName(String? v) {
  if (v == null || v.trim().length < 2) return 'Name must be at least 2 characters';
  if (!RegExp(r'^[a-zA-Z\s]+$').hasMatch(v.trim())) return 'Name: letters only';
  return null;
}

String? validateEmail(String? v) {
  if (v == null || v.isEmpty) return 'Email is required';
  if (!RegExp(r'^[\w.-]+@[\w.-]+\.\w{2,}$').hasMatch(v.trim())) {
    return 'Enter a valid email address';
  }
  return null;
}

String? validateCourse(String? v) {
  if (v == null || v.trim().isEmpty) return 'Course is required';
  return null;
}

String? validateGpa(String? v) {
  if (v == null || v.isEmpty) return 'GPA is required';
  final d = double.tryParse(v);
  if (d == null || d < 0.0 || d > 4.0) return 'GPA must be between 0.0 and 4.0';
  return null;
}

// ── Student List Screen ───────────────────────────────────────
class StudentListScreen extends StatefulWidget {
  const StudentListScreen({super.key});

  @override
  State<StudentListScreen> createState() => _StudentListScreenState();
}

class _StudentListScreenState extends State<StudentListScreen> {
  List<Student> _students = [];
  bool _loading = true;
  String _query = '';
  Map<String, dynamic> _stats = {};
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final students =
    await DatabaseHelper.instance.getAll(query: _query);
    final stats = await DatabaseHelper.instance.getStats();
    setState(() {
      _students = students;
      _stats = stats;
      _loading = false;
    });
  }

  Future<void> _deleteStudent(Student s) async {
    await DatabaseHelper.instance.delete(s.id!);
    _loadData();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${s.name} deleted'),
        backgroundColor: Colors.red,
        action: SnackBarAction(
          label: 'OK',
          textColor: Colors.white,
          onPressed: () {},
        ),
      ),
    );
  }

  void _openForm({Student? student}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StudentFormScreen(student: student),
      ),
    );
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Manager',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.bar_chart),
            onPressed: _loadData,
            tooltip: 'Refresh Stats',
          )
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search by name, email or course…',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none),
              ),
              onChanged: (v) {
                _query = v;
                _loadData();
              },
            ),
          ),
        ),
      ),

      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          // ── Stats Bar ──────────────────────────────
          _StatsBar(stats: _stats),

          // ── List ───────────────────────────────────
          Expanded(
            child: _students.isEmpty
                ? const Center(
                child: Text('No students found.\nTap + to add one.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey)))
                : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _students.length,
              itemBuilder: (context, i) => _StudentCard(
                student: _students[i],
                onEdit: () => _openForm(student: _students[i]),
                onDelete: () => _deleteStudent(_students[i]),
              ),
            ),
          ),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Student'),
        backgroundColor: const Color(0xFF43CEA2),
        foregroundColor: Colors.white,
      ),
    );
  }
}

// ── Stats Bar ────────────────────────────────────────────────
class _StatsBar extends StatelessWidget {
  final Map<String, dynamic> stats;
  const _StatsBar({required this.stats});

  @override
  Widget build(BuildContext context) {
    final total = stats['total'] ?? 0;
    final avg = (stats['avgGpa'] as double? ?? 0.0).toStringAsFixed(2);
    final top = stats['topCourse'] ?? 'N/A';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      color: const Color(0xFFE8FBF5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _StatItem(icon: Icons.people, label: 'Total', value: '$total'),
          _StatItem(icon: Icons.grade, label: 'Avg GPA', value: avg),
          _StatItem(icon: Icons.school, label: 'Top Course', value: '$top'),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _StatItem(
      {required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: const Color(0xFF43CEA2), size: 20),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(
                fontWeight: FontWeight.bold, fontSize: 14)),
        Text(label,
            style: const TextStyle(fontSize: 11, color: Colors.black54)),
      ],
    );
  }
}

// ── Student Card ─────────────────────────────────────────────
class _StudentCard extends StatelessWidget {
  final Student student;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _StudentCard(
      {required this.student,
        required this.onEdit,
        required this.onDelete});

  Color get _gpaColor {
    if (student.gpa >= 3.5) return Colors.green;
    if (student.gpa >= 2.5) return Colors.orange;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            // Avatar
            CircleAvatar(
              radius: 24,
              backgroundColor: const Color(0xFF43CEA2).withOpacity(0.15),
              child: Text(
                student.name.substring(0, 1).toUpperCase(),
                style: const TextStyle(
                    color: Color(0xFF43CEA2),
                    fontWeight: FontWeight.bold,
                    fontSize: 20),
              ),
            ),
            const SizedBox(width: 12),
            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(student.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15)),
                  Text(student.email,
                      style: const TextStyle(
                          fontSize: 12, color: Colors.black54)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(student.course,
                            style: const TextStyle(
                                fontSize: 11, color: Colors.blue)),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: _gpaColor.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                            'GPA ${student.gpa.toStringAsFixed(1)}',
                            style: TextStyle(
                                fontSize: 11,
                                color: _gpaColor,
                                fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Actions
            Column(
              children: [
                IconButton(
                  icon: const Icon(Icons.edit, color: Colors.blue, size: 20),
                  onPressed: onEdit,
                  tooltip: 'Edit',
                ),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                  onPressed: () => _confirmDelete(context),
                  tooltip: 'Delete',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Student'),
        content: Text('Remove ${student.name} from the database?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              onDelete();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child:
            const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

// ── Student Form Screen ───────────────────────────────────────
class StudentFormScreen extends StatefulWidget {
  final Student? student;
  const StudentFormScreen({super.key, this.student});

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _gpaCtrl = TextEditingController();

  String? _selectedCourse;
  bool _saving = false;

  static const _courses = [
    'Computer Science', 'Software Engineering', 'Data Science',
    'Cyber Security', 'Artificial Intelligence', 'Networking',
  ];

  bool get _isEditing => widget.student != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final s = widget.student!;
      _nameCtrl.text = s.name;
      _emailCtrl.text = s.email;
      _gpaCtrl.text = s.gpa.toString();
      _selectedCourse = s.course;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _gpaCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    try {
      final student = Student(
        id: widget.student?.id,
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        course: _selectedCourse!,
        gpa: double.parse(_gpaCtrl.text.trim()),
        createdAt: widget.student?.createdAt ?? DateTime.now(),
      );

      if (_isEditing) {
        await DatabaseHelper.instance.update(student);
      } else {
        await DatabaseHelper.instance.insert(student);
      }

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEditing ? 'Student updated!' : 'Student added!'),
          backgroundColor: const Color(0xFF43CEA2),
        ),
      );
    } catch (e) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Student' : 'Add Student'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // Hero banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF43CEA2), Color(0xFF185A9D)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: Colors.white30,
                      child: Icon(
                          _isEditing ? Icons.edit : Icons.person_add,
                          color: Colors.white,
                          size: 36),
                    ),
                    const SizedBox(height: 8),
                    Text(
                        _isEditing ? 'Update Student Record' : 'New Student',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 18)),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // Name
              TextFormField(
                controller: _nameCtrl,
                decoration: _inputDecoration('Full Name', Icons.person),
                validator: validateName,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 16),

              // Email
              TextFormField(
                controller: _emailCtrl,
                decoration: _inputDecoration('Email Address', Icons.email),
                validator: validateEmail,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 16),

              // Course dropdown
              DropdownButtonFormField<String>(
                value: _selectedCourse,
                decoration: _inputDecoration('Course', Icons.school),
                items: _courses
                    .map((c) =>
                    DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setState(() => _selectedCourse = v),
                validator: (_) => validateCourse(_selectedCourse),
              ),
              const SizedBox(height: 16),

              // GPA
              TextFormField(
                controller: _gpaCtrl,
                decoration: _inputDecoration('GPA (0.0 – 4.0)', Icons.grade),
                validator: validateGpa,
                keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 32),

              // Save button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                      : Icon(_isEditing ? Icons.save : Icons.add),
                  label: Text(_isEditing ? 'Save Changes' : 'Add Student',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF43CEA2),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      );
}
