import 'package:freezed_annotation/freezed_annotation.dart';

part 'classroom_model.freezed.dart';
part 'classroom_model.g.dart';

@freezed
abstract class ClassroomModel with _$ClassroomModel {
  const factory ClassroomModel({
    @JsonKey(name: '_id') required String id,
    required String name,
    String? description,
    @Default([]) List<String> subjects,
    @Default('Shift-1') String shift,
    String? classTeacherId,
    @Default('') String classTeacherName,
    // Master switch for this class's internal (class/subject teacher) exam marks.
    // Default true; turn off for classes that don't use internals (e.g. UKG).
    @Default(true) bool internalMarksEnabled,
  }) = _ClassroomModel;

  factory ClassroomModel.fromJson(Map<String, dynamic> json) => _$ClassroomModelFromJson(json);
}
