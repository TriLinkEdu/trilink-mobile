import 'package:flutter/material.dart';

import '../../../../core/services/api_service.dart';
import '../../../../core/network/api_exceptions.dart';
import '../../../../core/validation/validators.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/shimmer_loading.dart';

/// Teacher → Add / update a homeroom remark (`POST /report-cards/remarks`).
///
/// Requires `studentId` and a term selection. Term list is loaded from the
/// active academic year (`GET /academic-years/:yearId/terms`).
class TeacherRemarkFormScreen extends StatefulWidget {
  final String studentId;
  final String studentName;
  const TeacherRemarkFormScreen({
    super.key,
    required this.studentId,
    required this.studentName,
  });

  @override
  State<TeacherRemarkFormScreen> createState() =>
      _TeacherRemarkFormScreenState();
}

class _TeacherRemarkFormScreenState extends State<TeacherRemarkFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _remarkCtrl = TextEditingController();
  final _conductCtrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<Map<String, dynamic>> _terms = const [];
  String? _termId;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _remarkCtrl.dispose();
    _conductCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      final year = await ApiService().getActiveAcademicYear();
      final yearId = (year['id'] ?? (year['data'] as Map?)?['id']) as String?;
      if (yearId == null || yearId.isEmpty) {
        throw Exception('No active academic year.');
      }
      final terms = await ApiService().getAcademicYearTerms(yearId);
      if (!mounted) return;
      setState(() {
        _terms = terms.whereType<Map<String, dynamic>>().toList();
        _termId = _terms.isNotEmpty ? _terms.first['id'] as String? : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load terms: $e';
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      AppToast.warning(context, 'Please fix the highlighted fields.');
      return;
    }
    if (_termId == null || _termId!.isEmpty) {
      AppToast.warning(context, 'Please pick a term first.');
      return;
    }
    if (_remarkCtrl.text.trim().isEmpty && _conductCtrl.text.trim().isEmpty) {
      AppToast.warning(
        context,
        'Enter a remark or conduct grade before saving.',
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiService().submitRemark(
        studentId: widget.studentId,
        termId: _termId!,
        remark: _remarkCtrl.text.trim().isEmpty
            ? null
            : _remarkCtrl.text.trim(),
        conductGrade: _conductCtrl.text.trim().isEmpty
            ? null
            : _conductCtrl.text.trim(),
      );
      if (!mounted) return;
      AppToast.success(context, 'Remark saved.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, userMessage(e, fallback: 'Save failed: '));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Remark — ${widget.studentName}')),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: SkeletonListTiles(count: 4, showAvatar: false),
            )
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _termId,
                      decoration: const InputDecoration(
                        labelText: 'Term',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.event_note),
                      ),
                      items: _terms
                          .map(
                            (t) => DropdownMenuItem(
                              value: t['id'] as String?,
                              child: Text(t['name'] as String? ?? 'Term'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _termId = v),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _remarkCtrl,
                      maxLines: 6,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        labelText: 'Homeroom remark',
                        hintText:
                            'Excellent student, keep it up! Watch out for...',
                        border: OutlineInputBorder(),
                      ),
                      validator: Validators.text(
                        label: 'Remark',
                        max: 1000,
                        requiredField: false,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _conductCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Conduct grade',
                        hintText: 'A / B+ / C- / 0–100',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.grade_outlined),
                      ),
                      validator: Validators.conductGrade(),
                    ),
                    const SizedBox(height: 24),
                    AppButton(
                      label: 'Save remark',
                      icon: Icons.save,
                      loading: _saving,
                      onPressed: _saving ? null : _submit,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
