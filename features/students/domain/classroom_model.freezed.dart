// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'classroom_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ClassroomModel {

@JsonKey(name: '_id') String get id; String get name; String? get description; List<String> get subjects; String get shift; String? get classTeacherId; String get classTeacherName;// Master switch for this class's internal (class/subject teacher) exam marks.
// Default true; turn off for classes that don't use internals (e.g. UKG).
 bool get internalMarksEnabled;
/// Create a copy of ClassroomModel
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ClassroomModelCopyWith<ClassroomModel> get copyWith => _$ClassroomModelCopyWithImpl<ClassroomModel>(this as ClassroomModel, _$identity);

  /// Serializes this ClassroomModel to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ClassroomModel&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&const DeepCollectionEquality().equals(other.subjects, subjects)&&(identical(other.shift, shift) || other.shift == shift)&&(identical(other.classTeacherId, classTeacherId) || other.classTeacherId == classTeacherId)&&(identical(other.classTeacherName, classTeacherName) || other.classTeacherName == classTeacherName)&&(identical(other.internalMarksEnabled, internalMarksEnabled) || other.internalMarksEnabled == internalMarksEnabled));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,name,description,const DeepCollectionEquality().hash(subjects),shift,classTeacherId,classTeacherName,internalMarksEnabled);

@override
String toString() {
  return 'ClassroomModel(id: $id, name: $name, description: $description, subjects: $subjects, shift: $shift, classTeacherId: $classTeacherId, classTeacherName: $classTeacherName, internalMarksEnabled: $internalMarksEnabled)';
}


}

/// @nodoc
abstract mixin class $ClassroomModelCopyWith<$Res>  {
  factory $ClassroomModelCopyWith(ClassroomModel value, $Res Function(ClassroomModel) _then) = _$ClassroomModelCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '_id') String id, String name, String? description, List<String> subjects, String shift, String? classTeacherId, String classTeacherName, bool internalMarksEnabled
});




}
/// @nodoc
class _$ClassroomModelCopyWithImpl<$Res>
    implements $ClassroomModelCopyWith<$Res> {
  _$ClassroomModelCopyWithImpl(this._self, this._then);

  final ClassroomModel _self;
  final $Res Function(ClassroomModel) _then;

/// Create a copy of ClassroomModel
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? description = freezed,Object? subjects = null,Object? shift = null,Object? classTeacherId = freezed,Object? classTeacherName = null,Object? internalMarksEnabled = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,subjects: null == subjects ? _self.subjects : subjects // ignore: cast_nullable_to_non_nullable
as List<String>,shift: null == shift ? _self.shift : shift // ignore: cast_nullable_to_non_nullable
as String,classTeacherId: freezed == classTeacherId ? _self.classTeacherId : classTeacherId // ignore: cast_nullable_to_non_nullable
as String?,classTeacherName: null == classTeacherName ? _self.classTeacherName : classTeacherName // ignore: cast_nullable_to_non_nullable
as String,internalMarksEnabled: null == internalMarksEnabled ? _self.internalMarksEnabled : internalMarksEnabled // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [ClassroomModel].
extension ClassroomModelPatterns on ClassroomModel {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ClassroomModel value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ClassroomModel() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ClassroomModel value)  $default,){
final _that = this;
switch (_that) {
case _ClassroomModel():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ClassroomModel value)?  $default,){
final _that = this;
switch (_that) {
case _ClassroomModel() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String name,  String? description,  List<String> subjects,  String shift,  String? classTeacherId,  String classTeacherName,  bool internalMarksEnabled)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ClassroomModel() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.subjects,_that.shift,_that.classTeacherId,_that.classTeacherName,_that.internalMarksEnabled);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String name,  String? description,  List<String> subjects,  String shift,  String? classTeacherId,  String classTeacherName,  bool internalMarksEnabled)  $default,) {final _that = this;
switch (_that) {
case _ClassroomModel():
return $default(_that.id,_that.name,_that.description,_that.subjects,_that.shift,_that.classTeacherId,_that.classTeacherName,_that.internalMarksEnabled);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '_id')  String id,  String name,  String? description,  List<String> subjects,  String shift,  String? classTeacherId,  String classTeacherName,  bool internalMarksEnabled)?  $default,) {final _that = this;
switch (_that) {
case _ClassroomModel() when $default != null:
return $default(_that.id,_that.name,_that.description,_that.subjects,_that.shift,_that.classTeacherId,_that.classTeacherName,_that.internalMarksEnabled);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ClassroomModel implements ClassroomModel {
  const _ClassroomModel({@JsonKey(name: '_id') required this.id, required this.name, this.description, final  List<String> subjects = const [], this.shift = 'Shift-1', this.classTeacherId, this.classTeacherName = '', this.internalMarksEnabled = true}): _subjects = subjects;
  factory _ClassroomModel.fromJson(Map<String, dynamic> json) => _$ClassroomModelFromJson(json);

@override@JsonKey(name: '_id') final  String id;
@override final  String name;
@override final  String? description;
 final  List<String> _subjects;
@override@JsonKey() List<String> get subjects {
  if (_subjects is EqualUnmodifiableListView) return _subjects;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_subjects);
}

@override@JsonKey() final  String shift;
@override final  String? classTeacherId;
@override@JsonKey() final  String classTeacherName;
// Master switch for this class's internal (class/subject teacher) exam marks.
// Default true; turn off for classes that don't use internals (e.g. UKG).
@override@JsonKey() final  bool internalMarksEnabled;

/// Create a copy of ClassroomModel
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ClassroomModelCopyWith<_ClassroomModel> get copyWith => __$ClassroomModelCopyWithImpl<_ClassroomModel>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ClassroomModelToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ClassroomModel&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.description, description) || other.description == description)&&const DeepCollectionEquality().equals(other._subjects, _subjects)&&(identical(other.shift, shift) || other.shift == shift)&&(identical(other.classTeacherId, classTeacherId) || other.classTeacherId == classTeacherId)&&(identical(other.classTeacherName, classTeacherName) || other.classTeacherName == classTeacherName)&&(identical(other.internalMarksEnabled, internalMarksEnabled) || other.internalMarksEnabled == internalMarksEnabled));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,name,description,const DeepCollectionEquality().hash(_subjects),shift,classTeacherId,classTeacherName,internalMarksEnabled);

@override
String toString() {
  return 'ClassroomModel(id: $id, name: $name, description: $description, subjects: $subjects, shift: $shift, classTeacherId: $classTeacherId, classTeacherName: $classTeacherName, internalMarksEnabled: $internalMarksEnabled)';
}


}

/// @nodoc
abstract mixin class _$ClassroomModelCopyWith<$Res> implements $ClassroomModelCopyWith<$Res> {
  factory _$ClassroomModelCopyWith(_ClassroomModel value, $Res Function(_ClassroomModel) _then) = __$ClassroomModelCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '_id') String id, String name, String? description, List<String> subjects, String shift, String? classTeacherId, String classTeacherName, bool internalMarksEnabled
});




}
/// @nodoc
class __$ClassroomModelCopyWithImpl<$Res>
    implements _$ClassroomModelCopyWith<$Res> {
  __$ClassroomModelCopyWithImpl(this._self, this._then);

  final _ClassroomModel _self;
  final $Res Function(_ClassroomModel) _then;

/// Create a copy of ClassroomModel
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? description = freezed,Object? subjects = null,Object? shift = null,Object? classTeacherId = freezed,Object? classTeacherName = null,Object? internalMarksEnabled = null,}) {
  return _then(_ClassroomModel(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,subjects: null == subjects ? _self._subjects : subjects // ignore: cast_nullable_to_non_nullable
as List<String>,shift: null == shift ? _self.shift : shift // ignore: cast_nullable_to_non_nullable
as String,classTeacherId: freezed == classTeacherId ? _self.classTeacherId : classTeacherId // ignore: cast_nullable_to_non_nullable
as String?,classTeacherName: null == classTeacherName ? _self.classTeacherName : classTeacherName // ignore: cast_nullable_to_non_nullable
as String,internalMarksEnabled: null == internalMarksEnabled ? _self.internalMarksEnabled : internalMarksEnabled // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
