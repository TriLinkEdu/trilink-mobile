import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/services/api_service.dart';
import '../../shared/add_question_sheet.dart';
import '../../shared/load_view.dart';
import '../../shared/teacher_classes.dart';

class CreateExamScreen extends StatelessWidget {
  const CreateExamScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create New Exam')),
      body: LoadView<List<Map<String, dynamic>>>(
        load: () => ApiService().getMyClasses(),
        builder: (context, classes, _) => classes.isEmpty
            ? const Center(child: Text('You have no classes assigned yet.'))
            : _ExamForm(classes: classes),
      ),
    );
  }
}

class _ExamForm extends StatefulWidget {
  const _ExamForm({required this.classes});

  final List<Map<String, dynamic>> classes;

  @override
  State<_ExamForm> createState() => _ExamFormState();
}

class _ExamFormState extends State<_ExamForm> {
  final _title = TextEditingController();
  final _duration = TextEditingController(text: '30');
  late Map<String, dynamic> _class = widget.classes.first;
  DateTime _opensAt = DateTime.now().add(const Duration(hours: 1));
  List<Map<String, dynamic>>? _questions;
  final Map<String, int> _points = {};
  String? _questionError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadQuestions();
  }

  @override
  void dispose() {
    _title.dispose();
    _duration.dispose();
    super.dispose();
  }

  Future<void> _loadQuestions() async {
    final subjectId = _class['subjectId'] as String;
    try {
      final questions = await ApiService().getQuestions(subjectId: subjectId);
      if (!mounted || subjectId != _class['subjectId']) return;
      setState(() {
        _questions = questions;
        _questionError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _questionError = '$e');
    }
  }

  Future<void> _addQuestion() async {
    final saved = await showAddQuestionSheet(context, {
      _class['subjectId'] as String: _class['subjectName'] as String? ?? '',
    });
    if (saved) await _loadQuestions();
  }

  Future<void> _pickOpening() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _opensAt,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_opensAt),
    );
    if (time == null) return;
    setState(() {
      _opensAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  void _show(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _save({required bool publish}) async {
    final duration = int.tryParse(_duration.text.trim()) ?? 0;
    if (_title.text.trim().isEmpty) return _show('Please enter an exam title');
    if (duration <= 0) return _show('Enter the duration in minutes');
    if (publish && _points.isEmpty) {
      return _show('Select at least one question');
    }

    setState(() => _saving = true);
    try {
      await ApiService().createExam(
        title: _title.text.trim(),
        classOfferingId: _class['id'] as String,
        opensAt: _opensAt,
        durationMinutes: duration,
        questions: [
          for (final entry in _points.entries)
            (questionId: entry.key, points: entry.value),
        ],
        publish: publish,
      );
      if (!mounted) return;
      _show(publish ? 'Exam published!' : 'Draft saved!');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _show('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _points.values.fold<int>(0, (sum, p) => sum + p);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          controller: _title,
          decoration: const InputDecoration(labelText: 'Exam title'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _class['id'] as String,
          decoration: const InputDecoration(labelText: 'Class'),
          items: [
            for (final c in widget.classes)
              DropdownMenuItem(
                value: c['id'] as String,
                child: Text(classLabel(c)),
              ),
          ],
          onChanged: (id) {
            setState(() {
              _class = widget.classes.firstWhere((c) => c['id'] == id);
              _questions = null;
              _points.clear();
            });
            _loadQuestions();
          },
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Opens'),
          subtitle: Text(DateFormat('EEE, MMM d · h:mm a').format(_opensAt)),
          trailing: const Icon(Icons.event),
          onTap: _pickOpening,
        ),
        TextField(
          controller: _duration,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Duration (minutes)'),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'Questions · $total points',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: _addQuestion,
              icon: const Icon(Icons.add),
              label: const Text('New'),
            ),
          ],
        ),
        if (_questionError != null)
          TextButton(
            onPressed: _loadQuestions,
            child: Text('$_questionError Tap to retry.'),
          )
        else if (_questions == null)
          const Center(child: CircularProgressIndicator())
        else if (_questions!.isEmpty)
          const Text('No questions for this subject yet.')
        else
          for (final question in _questions!)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _points.containsKey(question['id']),
              title: Text(question['text'] as String),
              subtitle: Text(question['type'] as String),
              secondary: _points.containsKey(question['id'])
                  ? DropdownButton<int>(
                      value: _points[question['id']],
                      items: [
                        for (final p in const [1, 2, 5, 10, 20, 25, 50])
                          DropdownMenuItem(value: p, child: Text('$p pt')),
                      ],
                      onChanged: (p) => setState(
                        () => _points[question['id'] as String] = p!,
                      ),
                    )
                  : null,
              onChanged: (selected) => setState(() {
                final id = question['id'] as String;
                if (selected ?? false) {
                  _points[id] = 5;
                } else {
                  _points.remove(id);
                }
              }),
            ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _saving ? null : () => _save(publish: false),
                child: const Text('Save Draft'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _saving ? null : () => _save(publish: true),
                child: Text(_saving ? 'Saving…' : 'Publish'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
