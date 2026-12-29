import 'package:flutter/material.dart';

import '../../../../core/services/api_service.dart';
import '../../shared/load_view.dart';
import '../../shared/teacher_classes.dart';

class CreateGroupScreen extends StatelessWidget {
  const CreateGroupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Group')),
      body: LoadView<List<Map<String, dynamic>>>(
        load: loadMyStudents,
        builder: (context, students, _) => students.isEmpty
            ? const Center(
                child: Text('There are no students in your classes yet.'),
              )
            : _GroupForm(students: students),
      ),
    );
  }
}

class _GroupForm extends StatefulWidget {
  const _GroupForm({required this.students});

  final List<Map<String, dynamic>> students;

  @override
  State<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<_GroupForm> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final Set<String> _selected = {};
  String _query = '';
  bool _creating = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _show(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) return _show('Please enter a group name');
    if (_selected.isEmpty) return _show('Please select at least one student');
    setState(() => _creating = true);
    try {
      await ApiService().createGroupConversation(
        title: _name.text.trim(),
        description: _description.text.trim(),
        memberIds: _selected.toList(),
      );
      if (!mounted) return;
      _show('Group created successfully');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      _show('Failed to create group: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.toLowerCase();
    final visible = widget.students
        .where(
          (s) => '${s['name']} ${s['className']}'.toLowerCase().contains(query),
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Column(
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Group name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search students (${_selected.length} selected)',
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final student = visible[index];
              final id = student['studentId'] as String;
              return CheckboxListTile(
                value: _selected.contains(id),
                title: Text(student['name'] as String),
                subtitle: Text(student['className'] as String),
                onChanged: (checked) => setState(() {
                  if (checked ?? false) {
                    _selected.add(id);
                  } else {
                    _selected.remove(id);
                  }
                }),
              );
            },
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _creating ? null : _create,
                child: Text(_creating ? 'Creating…' : 'Create Group'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
