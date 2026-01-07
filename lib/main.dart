/// GuestNotes - Visitor Log App (Single-file Flutter example)
// File: lib/main.dart
// Usage:
// 1. Create a new Flutter project: `flutter create guestnotes`
// 2. Replace lib/main.dart with this file.
// 3. Add these dependencies to pubspec.yaml (under dependencies):
//
//   sqflite: ^2.2.8
//   path_provider: ^2.0.14
//   path: ^1.8.4
//   intl: ^0.18.1
//
// 4. flutter pub get
// 5. flutter run
//
// Notes:
// - This app stores all data locally using SQLite (sqflite).
// - Export attempts to save to external Downloads (if available) and falls back to app documents.
// - The code is single-file for convenience.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DatabaseHelper.instance.init();
  runApp(GuestNotesApp());
}

class GuestNotesApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GuestNotes',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.teal,
        useMaterial3: false,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: EdgeInsets.symmetric(vertical: 14, horizontal: 18),
          ),
        ),
      ),
      home: HomePage(),
    );
  }
}

// --------------------- Visitor Model ---------------------
class Visitor {
  int? id;
  String name;
  String? phone;
  String? host;
  String? reason;
  String? vehicle;
  String? note;
  DateTime timeIn;
  DateTime? timeOut;

  Visitor({
    this.id,
    required this.name,
    this.phone,
    this.host,
    this.reason,
    this.vehicle,
    this.note,
    DateTime? timeIn,
    this.timeOut,
  }) : timeIn = timeIn ?? DateTime.now();

  factory Visitor.fromMap(Map<String, dynamic> m) {
    return Visitor(
      id: m['id'] as int?,
      name: m['name'] as String,
      phone: m['phone'] as String?,
      host: m['host'] as String?,
      reason: m['reason'] as String?,
      vehicle: m['vehicle'] as String?,
      note: m['note'] as String?,
      timeIn: DateTime.parse(m['time_in'] as String),
      timeOut: m['time_out'] != null
          ? DateTime.parse(m['time_out'] as String)
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'host': host,
      'reason': reason,
      'vehicle': vehicle,
      'note': note,
      'time_in': timeIn.toIso8601String(),
      'time_out': timeOut?.toIso8601String(),
    };
  }

  List<String> toCsvRow(DateFormat fmt) {
    return [
      id?.toString() ?? '',
      name,
      phone ?? '',
      host ?? '',
      reason ?? '',
      vehicle ?? '',
      note ?? '',
      fmt.format(timeIn),
      timeOut != null ? fmt.format(timeOut!) : '',
    ];
  }
}

// --------------------- SQLite Helper ---------------------
class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    await init();
    return _database!;
  }

  Future<void> init() async {
    if (_database != null) return;
    Directory docs = await getApplicationDocumentsDirectory();
    final dbPath = p.join(docs.path, 'guestnotes.db');
    _database = await openDatabase(dbPath, version: 1, onCreate: _createDb);
  }

  FutureOr<void> _createDb(Database db, int version) async {
    await db.execute('''
      CREATE TABLE visitors (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        host TEXT,
        reason TEXT,
        vehicle TEXT,
        note TEXT,
        time_in TEXT NOT NULL,
        time_out TEXT
      )
    ''');
  }

  Future<int> insertVisitor(Visitor v) async {
    final db = await database;
    final id = await db.insert('visitors', v.toMap());
    return id;
  }

  Future<int> updateVisitor(Visitor v) async {
    final db = await database;
    return await db.update(
      'visitors',
      v.toMap(),
      where: 'id = ?',
      whereArgs: [v.id],
    );
  }

  Future<int> deleteVisitor(int id) async {
    final db = await database;
    return await db.delete('visitors', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Visitor>> getAllVisitors({
    String? searchQuery,
    DateTime? start,
    DateTime? end,
  }) async {
    final db = await database;
    String where = '';
    List<dynamic> args = [];
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      where += "name LIKE ?";
      args.add('%${searchQuery.trim()}%');
    }
    if (start != null) {
      if (where.isNotEmpty) where += ' AND ';
      where += "time_in >= ?";
      args.add(start.toIso8601String());
    }
    if (end != null) {
      if (where.isNotEmpty) where += ' AND ';
      where += "time_in <= ?";
      args.add(end.toIso8601String());
    }
    final rows = await db.query(
      'visitors',
      where: where.isEmpty ? null : where,
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'time_in DESC',
    );
    return rows.map((r) => Visitor.fromMap(r)).toList();
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.delete('visitors');
  }

  /// Export CSV. Prefer external Downloads (if available), otherwise app documents.
  Future<String> exportToCsv() async {
    final visitors = await getAllVisitors();
    final fmt = DateFormat('yyyy-MM-dd HH:mm:ss');
    final header = [
      'ID',
      'Name',
      'Phone',
      'Host',
      'Reason',
      'Vehicle',
      'Note',
      'Time In',
      'Time Out',
    ];
    final rows = <List<String>>[
      header,
      ...visitors.map((v) => v.toCsvRow(fmt)),
    ];
    final csv = rows
        .map((r) => r.map((c) => '"' + c.replaceAll('"', '""') + '"').join(','))
        .join('\n');

    // filename
    final filename =
        'guestnotes_export_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.csv';

    try {
      // Try external downloads dir (Android): getExternalStorageDirectories
      final externalDirs = await getExternalStorageDirectories(
        type: StorageDirectory.downloads,
      );
      if (externalDirs != null && externalDirs.isNotEmpty) {
        final dir = externalDirs.first;
        final file = File(p.join(dir.path, filename));
        await file.create(recursive: true);
        await file.writeAsString(csv);
        return file.path;
      }
    } catch (e) {
      // ignore and fallback to app documents
    }

    // Fallback: app documents directory
    final docs = await getApplicationDocumentsDirectory();
    final file = File(p.join(docs.path, filename));
    await file.writeAsString(csv);
    return file.path;
  }
}

// --------------------- UI ---------------------
class HomePage extends StatefulWidget {
  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Visitor> _visitors = [];
  bool _loading = true;
  final _searchCtl = TextEditingController();
  DateTime? _filterStart;
  DateTime? _filterEnd;

  @override
  void initState() {
    super.initState();
    _load();
    _searchCtl.addListener(() {
      // trigger rebuild for suffixIcon
      setState(() {});
    });
  }

  Future<void> _load({String? q}) async {
    setState(() => _loading = true);
    final list = await DatabaseHelper.instance.getAllVisitors(
      searchQuery: q ?? _searchCtl.text,
      start: _filterStart,
      end: _filterEnd,
    );
    setState(() {
      _visitors = list;
      _loading = false;
    });
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _filterStart ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(
        () => _filterStart = DateTime(picked.year, picked.month, picked.day),
      );
      await _load();
    }
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _filterEnd ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(
        () => _filterEnd = DateTime(
          picked.year,
          picked.month,
          picked.day,
          23,
          59,
          59,
        ),
      );
      await _load();
    }
  }

  void _clearFilters() async {
    setState(() {
      _filterStart = null;
      _filterEnd = null;
      _searchCtl.clear();
    });
    await _load();
  }

  Future<void> _exportCsv() async {
    final path = await DatabaseHelper.instance.exportToCsv();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Exported CSV to: $path'),
        action: SnackBarAction(
          label: 'Copy path',
          onPressed: () {
            Clipboard.setData(ClipboardData(text: path));
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('Path copied')));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.note_alt),
            SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('GuestNotes'),
                Text(
                  'Visitor log • Offline',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.download),
            tooltip: 'Export CSV',
            onPressed: _exportCsv,
          ),
          IconButton(
            icon: Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SettingsPage(onClear: () => _load()),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            children: [
              // Search
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtl,
                      decoration: InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search by name...',
                        suffixIcon: _searchCtl.text.isNotEmpty
                            ? IconButton(
                                icon: Icon(Icons.clear),
                                onPressed: () {
                                  _searchCtl.clear();
                                  _load();
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: Colors.grey[50],
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onChanged: (v) async => await _load(q: v),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8),
              // Filters
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _pickStartDate,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Start Date',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          _filterStart != null
                              ? DateFormat('yyyy-MM-dd').format(_filterStart!)
                              : 'Any',
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: InkWell(
                      onTap: _pickEndDate,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'End Date',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          _filterEnd != null
                              ? DateFormat('yyyy-MM-dd').format(_filterEnd!)
                              : 'Any',
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _clearFilters,
                    child: Text('Clear'),
                  ),
                ],
              ),
              SizedBox(height: 12),
              // Visitor list
              Expanded(
                child: _loading
                    ? Center(child: CircularProgressIndicator())
                    : _visitors.isEmpty
                    ? Center(child: Text('No visitors yet. Tap + to add.'))
                    : RefreshIndicator(
                        onRefresh: () => _load(),
                        child: ListView.builder(
                          itemCount: _visitors.length,
                          itemBuilder: (context, i) {
                            final v = _visitors[i];
                            return VisitorTile(visitor: v, onUpdated: _load);
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: Icon(Icons.add),
        label: Text('Add Visitor'),
        onPressed: () async {
          final added = await Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => AddEditVisitorPage()),
          ); // new entry
          if (added == true) _load();
        },
      ),
    );
  }
}

class VisitorTile extends StatelessWidget {
  final Visitor visitor;
  final VoidCallback onUpdated;
  VisitorTile({required this.visitor, required this.onUpdated});

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    final timeIn = fmt.format(visitor.timeIn);
    final timeOut = visitor.timeOut != null
        ? fmt.format(visitor.timeOut!)
        : null;
    final checkedOut = visitor.timeOut != null;
    return Card(
      margin: EdgeInsets.symmetric(vertical: 6),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: 16),
        leading: CircleAvatar(
          backgroundColor: checkedOut ? Colors.grey[300] : Colors.teal,
          child: Text(
            _initials(visitor.name),
            style: TextStyle(
              color: checkedOut ? Colors.black54 : Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          visitor.name,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            decoration: checkedOut
                ? TextDecoration.lineThrough
                : TextDecoration.none,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (visitor.host != null && visitor.host!.isNotEmpty)
              Text('Host: ${visitor.host}'),
            Text('In: $timeIn' + (timeOut != null ? '\nOut: $timeOut' : '')),
            if (visitor.reason != null && visitor.reason!.isNotEmpty)
              Text('Reason: ${visitor.reason}'),
          ],
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (visitor.timeOut == null)
              ElevatedButton(
                child: Text('Check-out'),
                onPressed: () async {
                  final v = Visitor(
                    id: visitor.id,
                    name: visitor.name,
                    phone: visitor.phone,
                    host: visitor.host,
                    reason: visitor.reason,
                    vehicle: visitor.vehicle,
                    note: visitor.note,
                    timeIn: visitor.timeIn,
                    timeOut: DateTime.now(),
                  );
                  await DatabaseHelper.instance.updateVisitor(v);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('${visitor.name} checked out')),
                  );
                  onUpdated();
                },
              )
            else
              Icon(Icons.check, color: Colors.green),
          ],
        ),
        onTap: () async {
          final changed = await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => VisitorDetailPage(visitorId: visitor.id!),
            ),
          );
          if (changed == true) onUpdated();
        },
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '';
    if (parts.length == 1) return parts[0].substring(0, 1).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
}

class AddEditVisitorPage extends StatefulWidget {
  final Visitor? existing;
  AddEditVisitorPage({this.existing});
  @override
  _AddEditVisitorPageState createState() => _AddEditVisitorPageState();
}

class _AddEditVisitorPageState extends State<AddEditVisitorPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtl = TextEditingController();
  final _phoneCtl = TextEditingController();
  final _hostCtl = TextEditingController();
  final _reasonCtl = TextEditingController();
  final _vehicleCtl = TextEditingController();
  final _noteCtl = TextEditingController();
  DateTime _timeIn = DateTime.now();
  DateTime? _timeOut;

  // Limits
  static const int nameMax = 100;
  static const int phoneMax = 20;

  bool get _isExistingCheckedOut => widget.existing?.timeOut != null;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final e = widget.existing!;
      _nameCtl.text = e.name;
      _phoneCtl.text = e.phone ?? '';
      _hostCtl.text = e.host ?? '';
      _reasonCtl.text = e.reason ?? '';
      _vehicleCtl.text = e.vehicle ?? '';
      _noteCtl.text = e.note ?? '';
      _timeIn = e.timeIn;
      _timeOut = e.timeOut;
    }
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    _phoneCtl.dispose();
    _hostCtl.dispose();
    _reasonCtl.dispose();
    _vehicleCtl.dispose();
    _noteCtl.dispose();
    super.dispose();
  }

  Future<void> _pickTimeIn() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _timeIn,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_timeIn),
    );
    if (time == null) return;
    setState(
      () => _timeIn = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _pickTimeOut() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _timeOut ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_timeOut ?? DateTime.now()),
    );
    if (time == null) return;
    setState(
      () => _timeOut = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final v = Visitor(
      id: widget.existing?.id,
      name: _nameCtl.text.trim(),
      phone: _phoneCtl.text.trim().isEmpty ? null : _phoneCtl.text.trim(),
      host: _hostCtl.text.trim().isEmpty ? null : _hostCtl.text.trim(),
      reason: _reasonCtl.text.trim().isEmpty ? null : _reasonCtl.text.trim(),
      vehicle: _vehicleCtl.text.trim().isEmpty ? null : _vehicleCtl.text.trim(),
      note: _noteCtl.text.trim().isEmpty ? null : _noteCtl.text.trim(),
      timeIn: _timeIn,
      timeOut: _timeOut,
    );
    if (widget.existing == null) {
      await DatabaseHelper.instance.insertVisitor(v);
      Navigator.of(context).pop(true);
    } else {
      // If the existing record was checked out, ensure name wasn't changed server-side
      if (_isExistingCheckedOut) {
        // Force the preserved name to existing.name to avoid any tampering
        v.name = widget.existing!.name;
      }
      await DatabaseHelper.instance.updateVisitor(v);
      Navigator.of(context).pop(true);
    }
  }

  String? _validatePhone(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final trimmed = v.trim();
    // Simple phone validation allowing + and digits and spaces/hyphens
    final regex = RegExp(r'^[\+\d][\d\s\-]{5,}$');
    if (trimmed.length > phoneMax)
      return 'Phone must be at most $phoneMax chars';
    if (!regex.hasMatch(trimmed)) return 'Enter a valid phone number';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    final isEditing = widget.existing != null;
    final nameReadOnly = isEditing && _isExistingCheckedOut;
    return Scaffold(
      appBar: AppBar(title: Text(isEditing ? 'Edit Visitor' : 'Add Visitor')),
      body: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              // Visitor Name (read-only if checked out)
              TextFormField(
                controller: _nameCtl,
                decoration: InputDecoration(
                  labelText: 'Visitor Name',
                  helperText: nameReadOnly
                      ? 'Name locked after check-out'
                      : null,
                  border: OutlineInputBorder(),
                ),
                readOnly: nameReadOnly,
                maxLength: nameMax,
                validator: (v) {
                  if (v == null || v.trim().isEmpty)
                    return 'Enter visitor name';
                  if (v.trim().length > nameMax)
                    return 'Name must be at most $nameMax characters';
                  return null;
                },
              ),
              SizedBox(height: 8),
              // Phone
              TextFormField(
                controller: _phoneCtl,
                decoration: InputDecoration(
                  labelText: 'Phone (optional)',
                  helperText: 'Include country code if available',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.phone,
                inputFormatters: [LengthLimitingTextInputFormatter(phoneMax)],
                maxLength: phoneMax,
                validator: _validatePhone,
              ),
              SizedBox(height: 8),
              TextFormField(
                controller: _hostCtl,
                decoration: InputDecoration(
                  labelText: 'Host (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              SizedBox(height: 8),
              TextFormField(
                controller: _reasonCtl,
                decoration: InputDecoration(
                  labelText: 'Reason (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              SizedBox(height: 8),
              TextFormField(
                controller: _vehicleCtl,
                decoration: InputDecoration(
                  labelText: 'Vehicle (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              SizedBox(height: 8),
              TextFormField(
                controller: _noteCtl,
                decoration: InputDecoration(
                  labelText: 'Note (optional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
              SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: 'Time In',
                        border: OutlineInputBorder(),
                      ),
                      controller: TextEditingController(
                        text: fmt.format(_timeIn),
                      ),
                      onTap: _pickTimeIn,
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: 'Time Out',
                        border: OutlineInputBorder(),
                      ),
                      controller: TextEditingController(
                        text: _timeOut != null ? fmt.format(_timeOut!) : '',
                      ),
                      onTap: _pickTimeOut,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16),
              ElevatedButton(onPressed: _save, child: Text('Save')),
            ],
          ),
        ),
      ),
    );
  }
}

class VisitorDetailPage extends StatefulWidget {
  final int visitorId;
  VisitorDetailPage({required this.visitorId});

  @override
  _VisitorDetailPageState createState() => _VisitorDetailPageState();
}

class _VisitorDetailPageState extends State<VisitorDetailPage> {
  Visitor? _visitor;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await DatabaseHelper.instance.getAllVisitors();
    setState(() {
      _visitor = list.firstWhere(
        (v) => v.id == widget.visitorId,
        orElse: () => throw 'Not found',
      );
      _loading = false;
    });
  }

  Future<void> _checkOut() async {
    if (_visitor == null) return;
    final updated = Visitor(
      id: _visitor!.id,
      name: _visitor!.name,
      phone: _visitor!.phone,
      host: _visitor!.host,
      reason: _visitor!.reason,
      vehicle: _visitor!.vehicle,
      note: _visitor!.note,
      timeIn: _visitor!.timeIn,
      timeOut: DateTime.now(),
    );
    await DatabaseHelper.instance.updateVisitor(updated);
    await _load();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('${_visitor!.name} checked out')));
    Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    if (_visitor == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete visitor?'),
        content: Text('This will permanently delete the visitor entry.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await DatabaseHelper.instance.deleteVisitor(_visitor!.id!);
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return Scaffold(
        appBar: AppBar(title: Text('Visitor')),
        body: Center(child: CircularProgressIndicator()),
      );
    final v = _visitor!;
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    final checkedOut = v.timeOut != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(v.name),
        actions: [
          // Hide edit if checked out (name locked and editing discouraged)
          if (!checkedOut)
            IconButton(
              icon: Icon(Icons.edit),
              onPressed: () async {
                final fresh = await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AddEditVisitorPage(existing: v),
                  ),
                );
                if (fresh == true) _load();
              },
            ),
          IconButton(icon: Icon(Icons.delete), onPressed: _delete),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: ListView(
          children: [
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Name'),
                      subtitle: Text(v.name),
                    ),
                    if (v.phone != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Phone'),
                        subtitle: Text(v.phone!),
                      ),
                    if (v.host != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Host'),
                        subtitle: Text(v.host!),
                      ),
                    if (v.reason != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Reason'),
                        subtitle: Text(v.reason!),
                      ),
                    if (v.vehicle != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Vehicle'),
                        subtitle: Text(v.vehicle!),
                      ),
                    if (v.note != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Note'),
                        subtitle: Text(v.note!),
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Time In'),
                      subtitle: Text(fmt.format(v.timeIn)),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Time Out'),
                      subtitle: Text(
                        v.timeOut != null
                            ? fmt.format(v.timeOut!)
                            : 'Not checked out yet',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 20),
            if (!checkedOut)
              ElevatedButton.icon(
                onPressed: _checkOut,
                icon: Icon(Icons.logout),
                label: Text('Mark Check-out'),
                style: ElevatedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: EdgeInsets.symmetric(vertical: 14),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  final VoidCallback onClear;
  SettingsPage({required this.onClear});

  Future<void> _confirmClear(BuildContext context) async {
    final c = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Clear all entries?'),
        content: Text('This will remove ALL visitor entries permanently.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Clear'),
          ),
        ],
      ),
    );
    if (c == true) {
      await DatabaseHelper.instance.clearAll();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('All entries cleared')));
      onClear();
      Navigator.of(context).pop();
    }
  }

  Future<void> _export(BuildContext context) async {
    final path = await DatabaseHelper.instance.exportToCsv();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('CSV exported: $path'),
        action: SnackBarAction(
          label: 'Copy',
          onPressed: () {
            Clipboard.setData(ClipboardData(text: path));
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('Path copied to clipboard')));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Settings')),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: ListView(
          children: [
            ListTile(
              leading: Icon(Icons.download),
              title: Text('Export CSV'),
              subtitle: Text(
                'Export all visitor entries to a CSV file in Downloads (preferred) or app documents.',
              ),
              onTap: () => _export(context),
            ),
            ListTile(
              leading: Icon(Icons.delete_forever),
              title: Text('Clear all entries'),
              subtitle: Text('Delete all visitor data from this device'),
              onTap: () => _confirmClear(context),
            ),
            Divider(),
            ListTile(
              title: Text('About GuestNotes'),
              subtitle: Text(
                'GuestNotes is a lightweight offline visitor log designed for estates and lodges.',
              ),
            ),
            ListTile(
              title: Text('Privacy'),
              subtitle: Text('All data is stored locally on your device.'),
            ),
          ],
        ),
      ),
    );
  }
}
