import 'package:equatable/equatable.dart';
import '../models/grade_model.dart';

enum GradesStatus { initial, loading, loaded, error }

class GradesState extends Equatable {
  final GradesStatus status;
  final List<GradeModel> grades;
  final List<String> availableTerms;
  final String selectedTerm;
  final String? errorMessage;

  const GradesState({
    this.status = GradesStatus.initial,
    this.grades = const [],
    this.availableTerms = const [],
    this.selectedTerm = '',
    this.errorMessage,
  });

  GradesState copyWith({
    GradesStatus? status,
    List<GradeModel>? grades,
    List<String>? availableTerms,
    String? selectedTerm,
    String? errorMessage,
  }) {
    return GradesState(
      status: status ?? this.status,
      grades: grades ?? this.grades,
      availableTerms: availableTerms ?? this.availableTerms,
      selectedTerm: selectedTerm ?? this.selectedTerm,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [
    status,
    grades,
    availableTerms,
    selectedTerm,
    errorMessage,
  ];
}
