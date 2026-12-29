import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/services/api_service.dart';
import '../../shared/load_view.dart';
import '../../shared/teacher_classes.dart';

class CreateAnnouncementScreen extends StatelessWidget {
  const CreateAnnouncementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New Announcement')),
      body: LoadView<List<Map<String, dynamic>>>(
        load: () => ApiService().getMyClasses(),
        builder: (context, classes, _) => _AnnouncementForm(classes: classes),
      ),
    );
  }
}

class _AnnouncementForm extends StatefulWidget {
  const _AnnouncementForm({required this.classes});

  final List<Map<String, dynamic>> classes;

  @override
  State<_AnnouncementForm> createState() => _AnnouncementFormState();
}

class _AnnouncementFormState extends State<_AnnouncementForm> {
  final _title = TextEditingController();
  final _message = TextEditingController();

  /// A class offering id, or the audience name for a school-wide message.
  late String _target = widget.classes.isEmpty
      ? 'students'
      : widget.classes.first['id'] as String;
  DateTime? _publishAt;
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  void _show(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _publishAt ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time == null) return;
    setState(() {
      _publishAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _send() async {
    if (_title.text.trim().isEmpty) return _show('Please enter a title');
    if (_message.text.trim().isEmpty) return _show('Please enter a message');
    final schoolWide = _target == 'students' || _target == 'parents';
    setState(() => _sending = true);
    try {
      await ApiService().createAnnouncement(
        title: _title.text.trim(),
        body: _message.text.trim(),
        audience: schoolWide ? _target : 'class',
        classOfferingId: schoolWide ? null : _target,
        publishAt: _publishAt,
      );
      if (!mounted) return;
      _show(
        _publishAt == null ? 'Announcement sent!' : 'Announcement scheduled!',
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      _show('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _target,
          decoration: const InputDecoration(labelText: 'Send to'),
          items: [
            for (final c in widget.classes)
              DropdownMenuItem(
                value: c['id'] as String,
                child: Text('${classLabel(c)} (students and parents)'),
              ),
            const DropdownMenuItem(
              value: 'students',
              child: Text('All students'),
            ),
            const DropdownMenuItem(
              value: 'parents',
              child: Text('All parents'),
            ),
          ],
          onChanged: (v) => setState(() => _target = v!),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _title,
          decoration: const InputDecoration(labelText: 'Title'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _message,
          maxLines: 6,
          decoration: const InputDecoration(labelText: 'Message'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Schedule for later'),
          subtitle: _publishAt == null
              ? null
              : Text(DateFormat('EEE, MMM d · h:mm a').format(_publishAt!)),
          value: _publishAt != null,
          onChanged: (on) {
            if (on) {
              _pickSchedule();
            } else {
              setState(() => _publishAt = null);
            }
          },
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _sending ? null : _send,
          child: Text(_sending ? 'Sending…' : 'Send announcement'),
        ),
      ],
    );
  }
}
