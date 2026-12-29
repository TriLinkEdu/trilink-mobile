import 'package:flutter/material.dart';

import '../../../core/services/api_service.dart';

const _types = {
  'mcq': 'Multiple choice',
  'truefalse': 'True / False',
  'fillin': 'Fill in the blank',
  'essay': 'Essay (graded by you)',
};

/// Shows the new-question form. Resolves to true once a question is saved.
Future<bool> showAddQuestionSheet(
  BuildContext context,
  Map<String, String> subjects,
) async {
  if (subjects.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('You have no classes assigned yet.')),
    );
    return false;
  }
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddQuestionForm(subjects: subjects),
  );
  return saved ?? false;
}

class _AddQuestionForm extends StatefulWidget {
  const _AddQuestionForm({required this.subjects});

  final Map<String, String> subjects;

  @override
  State<_AddQuestionForm> createState() => _AddQuestionFormState();
}

class _AddQuestionFormState extends State<_AddQuestionForm> {
  final _form = GlobalKey<FormState>();
  final _stem = TextEditingController();
  final _answer = TextEditingController();
  final _options = List.generate(4, (_) => TextEditingController());
  late String _subjectId = widget.subjects.keys.first;
  String _type = 'mcq';
  int _correct = 0;
  bool _trueIsCorrect = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_stem, _answer, ..._options]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final options = switch (_type) {
      'mcq' => [for (final o in _options) o.text.trim()],
      'truefalse' => ['True', 'False'],
      _ => null,
    };
    final answer = switch (_type) {
      'mcq' => options![_correct],
      'truefalse' => _trueIsCorrect ? 'True' : 'False',
      'fillin' => _answer.text.trim(),
      _ => null,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService().createQuestion(
        type: _type,
        stem: _stem.text.trim(),
        subjectId: _subjectId,
        options: options,
        answerKey: answer,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Add question',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _subjectId,
                decoration: const InputDecoration(labelText: 'Subject'),
                items: [
                  for (final subject in widget.subjects.entries)
                    DropdownMenuItem(
                      value: subject.key,
                      child: Text(subject.value),
                    ),
                ],
                onChanged: (v) => setState(() => _subjectId = v!),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: [
                  for (final type in _types.entries)
                    DropdownMenuItem(value: type.key, child: Text(type.value)),
                ],
                onChanged: (v) => setState(() => _type = v!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _stem,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Question'),
                validator: _required,
              ),
              if (_type == 'mcq') ...[
                const SizedBox(height: 12),
                const Text('Options (select the correct one)'),
                RadioGroup<int>(
                  groupValue: _correct,
                  onChanged: (v) => setState(() => _correct = v!),
                  child: Column(
                    children: [
                      for (var i = 0; i < _options.length; i++)
                        Row(
                          children: [
                            Radio<int>(value: i),
                            Expanded(
                              child: TextFormField(
                                controller: _options[i],
                                decoration: InputDecoration(
                                  labelText: 'Option ${i + 1}',
                                ),
                                validator: _required,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
              if (_type == 'truefalse')
                SwitchListTile(
                  title: Text(
                    'Correct answer: ${_trueIsCorrect ? 'True' : 'False'}',
                  ),
                  value: _trueIsCorrect,
                  onChanged: (v) => setState(() => _trueIsCorrect = v),
                ),
              if (_type == 'fillin') ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _answer,
                  decoration: const InputDecoration(
                    labelText: 'Correct answer',
                  ),
                  validator: _required,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save question'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
