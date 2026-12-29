import 'package:flutter_bloc/flutter_bloc.dart';
import '../models/grade_model.dart';
import '../repositories/student_grades_repository.dart';
import 'grades_state.dart';

export 'grades_state.dart';

class GradesCubit extends Cubit<GradesState> {
  final StudentGradesRepository _repository;
  DateTime? _lastLoadedAt;

  static const Duration _ttl = Duration(seconds: 30);

  GradesCubit(this._repository) : super(const GradesState());

  Future<void> loadIfNeeded({String? term}) async {
    if (state.status == GradesStatus.loaded &&
        _lastLoadedAt != null &&
        DateTime.now().difference(_lastLoadedAt!) < _ttl &&
        (term == null || term == state.selectedTerm)) {
      return;
    }
    await loadGrades(term: term);
  }

  Future<void> loadGrades({String? term}) async {
    emit(state.copyWith(status: GradesStatus.loading));
    try {
      final all = await _repository.fetchGrades();
      final terms = _uniqueTermsNewestFirst(all);
      final preferred = term ?? state.selectedTerm;
      final selected = preferred.isNotEmpty && terms.contains(preferred)
          ? preferred
          : (terms.isNotEmpty ? terms.first : '');
      final grades = selected.isEmpty
          ? all
          : all.where((g) => g.term == selected).toList();
      emit(
        state.copyWith(
          status: GradesStatus.loaded,
          grades: grades,
          availableTerms: terms,
          selectedTerm: selected,
        ),
      );
      _lastLoadedAt = DateTime.now();
    } catch (e) {
      emit(
        state.copyWith(status: GradesStatus.error, errorMessage: e.toString()),
      );
    }
  }

  void switchTerm(String term) {
    if (term == state.selectedTerm) return;
    loadGrades(term: term);
  }

  /// Unique non-empty terms, newest-first (Fall Y > Spring Y > Fall Y-1 …).
  static List<String> _uniqueTermsNewestFirst(List<GradeModel> grades) {
    final terms = <String>{};
    for (final grade in grades) {
      final term = grade.term?.trim();
      if (term != null && term.isNotEmpty) terms.add(term);
    }
    final list = terms.toList()
      ..sort((a, b) {
        final pa = _parseTerm(a);
        final pb = _parseTerm(b);
        if (pa == null && pb == null) return b.compareTo(a);
        if (pa == null) return 1;
        if (pb == null) return -1;
        final yearCmp = pb.$1.compareTo(pa.$1);
        if (yearCmp != 0) return yearCmp;
        return pb.$2.compareTo(pa.$2);
      });
    return list;
  }

  /// Returns (year, seasonOrd) where higher seasonOrd is later in the year.
  /// Spring=0, Summer=1, Fall=2, Winter=3.
  static (int, int)? _parseTerm(String term) {
    final parts = term.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return null;
    final year = int.tryParse(parts.last);
    if (year == null) return null;
    final season = parts.first.toLowerCase();
    final seasonOrd = switch (season) {
      'spring' => 0,
      'summer' => 1,
      'fall' || 'autumn' => 2,
      'winter' => 3,
      _ => -1,
    };
    if (seasonOrd < 0) return null;
    return (year, seasonOrd);
  }
}
