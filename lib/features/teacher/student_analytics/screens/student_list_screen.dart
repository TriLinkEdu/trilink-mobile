import 'package:flutter/material.dart';

import '../../../shared/widgets/role_page_background.dart';
import '../../shared/load_view.dart';
import '../../shared/teacher_classes.dart';
import 'student_analytics_screen.dart';

class StudentListScreen extends StatefulWidget {
  const StudentListScreen({super.key});

  @override
  State<StudentListScreen> createState() => _StudentListScreenState();
}

class _StudentListScreenState extends State<StudentListScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Students')),
      body: RolePageBackground(
        flavor: RoleThemeFlavor.teacher,
        child: LoadView<List<Map<String, dynamic>>>(
          load: loadMyStudents,
          builder: (context, students, reload) {
            final visible = students
                .where(
                  (s) => (s['name'] as String).toLowerCase().contains(
                    _query.toLowerCase(),
                  ),
                )
                .toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: 'Search students...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async => reload(),
                    child: visible.isEmpty
                        ? ListView(
                            children: const [
                              Center(child: Text('No students found.')),
                            ],
                          )
                        : ListView.builder(
                            itemCount: visible.length,
                            itemBuilder: (context, index) {
                              final student = visible[index];
                              final name = student['name'] as String;
                              return ListTile(
                                leading: CircleAvatar(
                                  child: Text(
                                    name.isEmpty ? '?' : name[0].toUpperCase(),
                                  ),
                                ),
                                title: Text(name),
                                subtitle: Text(student['className'] as String),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => StudentAnalyticsScreen(
                                      studentId: student['studentId'] as String,
                                      studentName: name,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
