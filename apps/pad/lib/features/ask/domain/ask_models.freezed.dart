// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'ask_models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AskContext {

 Grade get grade; TextbookEdition get textbook;/// 有作答证据的章级知识点，最多 31 个。
 List<AskKnowledgeState> get knowledgeStates;/// 错题本里每个章级知识点还没掌握的错题，最多 31 个。
 List<AskMistakeSummary> get mistakes; AskSelection? get selection; List<TutorConversationMessage> get conversation; String get material;
/// Create a copy of AskContext
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AskContextCopyWith<AskContext> get copyWith => _$AskContextCopyWithImpl<AskContext>(this as AskContext, _$identity);

  /// Serializes this AskContext to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AskContext;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AskContext&&(identical(other.grade, _this.grade) || other.grade == _this.grade)&&(identical(other.textbook, _this.textbook) || other.textbook == _this.textbook)&&const DeepCollectionEquality().equals(other.knowledgeStates, _this.knowledgeStates)&&const DeepCollectionEquality().equals(other.mistakes, _this.mistakes)&&(identical(other.selection, _this.selection) || other.selection == _this.selection)&&const DeepCollectionEquality().equals(other.conversation, _this.conversation)&&(identical(other.material, _this.material) || other.material == _this.material));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AskContext;
  return Object.hash(runtimeType,_this.grade,_this.textbook,const DeepCollectionEquality().hash(_this.knowledgeStates),const DeepCollectionEquality().hash(_this.mistakes),_this.selection,const DeepCollectionEquality().hash(_this.conversation),_this.material);
}

@override
String toString() {
  final _this = this as AskContext;
  return 'AskContext(grade: ${_this.grade}, textbook: ${_this.textbook}, knowledgeStates: ${_this.knowledgeStates}, mistakes: ${_this.mistakes}, selection: ${_this.selection}, conversation: ${_this.conversation}, material: ${_this.material})';
}


}

/// @nodoc
abstract mixin class $AskContextCopyWith<$Res>  {
  factory $AskContextCopyWith(AskContext value, $Res Function(AskContext) _then) = _$AskContextCopyWithImpl;
@useResult
$Res call({
 Grade grade, TextbookEdition textbook, List<AskKnowledgeState> knowledgeStates, List<AskMistakeSummary> mistakes, AskSelection? selection, List<TutorConversationMessage> conversation, String material
});


$AskSelectionCopyWith<$Res>? get selection;

}
/// @nodoc
class _$AskContextCopyWithImpl<$Res>
    implements $AskContextCopyWith<$Res> {
  _$AskContextCopyWithImpl(this._self, this._then);

  final AskContext _self;
  final $Res Function(AskContext) _then;

/// Create a copy of AskContext
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? grade = null,Object? textbook = null,Object? knowledgeStates = null,Object? mistakes = null,Object? selection = freezed,Object? conversation = null,Object? material = null,}) {
  return _then(AskContext(
grade: null == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade,textbook: null == textbook ? _self.textbook : textbook // ignore: cast_nullable_to_non_nullable
as TextbookEdition,knowledgeStates: null == knowledgeStates ? _self.knowledgeStates : knowledgeStates // ignore: cast_nullable_to_non_nullable
as List<AskKnowledgeState>,mistakes: null == mistakes ? _self.mistakes : mistakes // ignore: cast_nullable_to_non_nullable
as List<AskMistakeSummary>,selection: freezed == selection ? _self.selection : selection // ignore: cast_nullable_to_non_nullable
as AskSelection?,conversation: null == conversation ? _self.conversation : conversation // ignore: cast_nullable_to_non_nullable
as List<TutorConversationMessage>,material: null == material ? _self.material : material // ignore: cast_nullable_to_non_nullable
as String,
  ));
}
/// Create a copy of AskContext
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AskSelectionCopyWith<$Res>? get selection {
    if (_self.selection == null) {
    return null;
  }

  return $AskSelectionCopyWith<$Res>(_self.selection!, (value) {
    return _then(_self.copyWith(selection: value));
  });
}
}


/// Adds pattern-matching-related methods to [AskContext].
extension AskContextPatterns on AskContext {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AskContext value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AskContext() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AskContext value)  $default,){
final _that = this;
switch (_that) {
case _AskContext():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AskContext value)?  $default,){
final _that = this;
switch (_that) {
case _AskContext() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( Grade grade,  TextbookEdition textbook,  List<AskKnowledgeState> knowledgeStates,  List<AskMistakeSummary> mistakes,  AskSelection? selection,  List<TutorConversationMessage> conversation,  String material)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AskContext() when $default != null:
return $default(_that.grade,_that.textbook,_that.knowledgeStates,_that.mistakes,_that.selection,_that.conversation,_that.material);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( Grade grade,  TextbookEdition textbook,  List<AskKnowledgeState> knowledgeStates,  List<AskMistakeSummary> mistakes,  AskSelection? selection,  List<TutorConversationMessage> conversation,  String material)  $default,) {final _that = this;
switch (_that) {
case _AskContext():
return $default(_that.grade,_that.textbook,_that.knowledgeStates,_that.mistakes,_that.selection,_that.conversation,_that.material);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( Grade grade,  TextbookEdition textbook,  List<AskKnowledgeState> knowledgeStates,  List<AskMistakeSummary> mistakes,  AskSelection? selection,  List<TutorConversationMessage> conversation,  String material)?  $default,) {final _that = this;
switch (_that) {
case _AskContext() when $default != null:
return $default(_that.grade,_that.textbook,_that.knowledgeStates,_that.mistakes,_that.selection,_that.conversation,_that.material);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AskContext implements AskContext {
  const _AskContext({required this.grade, required this.textbook,  List<AskKnowledgeState> knowledgeStates = const <AskKnowledgeState>[],  List<AskMistakeSummary> mistakes = const <AskMistakeSummary>[], this.selection,  List<TutorConversationMessage> conversation = const <TutorConversationMessage>[], this.material = ''}): _knowledgeStates = knowledgeStates,_mistakes = mistakes,_conversation = conversation;
  factory _AskContext.fromJson(Map<String, dynamic> json) => _$AskContextFromJson(json);

@override final  Grade grade;
@override final  TextbookEdition textbook;
/// 有作答证据的章级知识点，最多 31 个。
 final  List<AskKnowledgeState> _knowledgeStates;
/// 有作答证据的章级知识点，最多 31 个。
@override@JsonKey() List<AskKnowledgeState> get knowledgeStates {
  if (_knowledgeStates is EqualUnmodifiableListView) return _knowledgeStates;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_knowledgeStates);
}

/// 错题本里每个章级知识点还没掌握的错题，最多 31 个。
 final  List<AskMistakeSummary> _mistakes;
/// 错题本里每个章级知识点还没掌握的错题，最多 31 个。
@override@JsonKey() List<AskMistakeSummary> get mistakes {
  if (_mistakes is EqualUnmodifiableListView) return _mistakes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_mistakes);
}

@override final  AskSelection? selection;
 final  List<TutorConversationMessage> _conversation;
@override@JsonKey() List<TutorConversationMessage> get conversation {
  if (_conversation is EqualUnmodifiableListView) return _conversation;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_conversation);
}

@override@JsonKey() final  String material;

/// Create a copy of AskContext
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AskContextCopyWith<_AskContext> get copyWith => __$AskContextCopyWithImpl<_AskContext>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AskContextToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AskContext&&(identical(other.grade, grade) || other.grade == grade)&&(identical(other.textbook, textbook) || other.textbook == textbook)&&const DeepCollectionEquality().equals(other.knowledgeStates, _knowledgeStates)&&const DeepCollectionEquality().equals(other.mistakes, _mistakes)&&(identical(other.selection, selection) || other.selection == selection)&&const DeepCollectionEquality().equals(other.conversation, _conversation)&&(identical(other.material, material) || other.material == material));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,grade,textbook,const DeepCollectionEquality().hash(_knowledgeStates),const DeepCollectionEquality().hash(_mistakes),selection,const DeepCollectionEquality().hash(_conversation),material);
}

@override
String toString() {
    return 'AskContext(grade: $grade, textbook: $textbook, knowledgeStates: $knowledgeStates, mistakes: $mistakes, selection: $selection, conversation: $conversation, material: $material)';
}


}

/// @nodoc
abstract mixin class _$AskContextCopyWith<$Res> implements $AskContextCopyWith<$Res> {
  factory _$AskContextCopyWith(_AskContext value, $Res Function(_AskContext) _then) = __$AskContextCopyWithImpl;
@override @useResult
$Res call({
 Grade grade, TextbookEdition textbook, List<AskKnowledgeState> knowledgeStates, List<AskMistakeSummary> mistakes, AskSelection? selection, List<TutorConversationMessage> conversation, String material
});


@override $AskSelectionCopyWith<$Res>? get selection;

}
/// @nodoc
class __$AskContextCopyWithImpl<$Res>
    implements _$AskContextCopyWith<$Res> {
  __$AskContextCopyWithImpl(this._self, this._then);

  final _AskContext _self;
  final $Res Function(_AskContext) _then;

/// Create a copy of AskContext
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? grade = null,Object? textbook = null,Object? knowledgeStates = null,Object? mistakes = null,Object? selection = freezed,Object? conversation = null,Object? material = null,}) {
  return _then(_AskContext(
grade: null == grade ? _self.grade : grade // ignore: cast_nullable_to_non_nullable
as Grade,textbook: null == textbook ? _self.textbook : textbook // ignore: cast_nullable_to_non_nullable
as TextbookEdition,knowledgeStates: null == knowledgeStates ? _self._knowledgeStates : knowledgeStates // ignore: cast_nullable_to_non_nullable
as List<AskKnowledgeState>,mistakes: null == mistakes ? _self._mistakes : mistakes // ignore: cast_nullable_to_non_nullable
as List<AskMistakeSummary>,selection: freezed == selection ? _self.selection : selection // ignore: cast_nullable_to_non_nullable
as AskSelection?,conversation: null == conversation ? _self._conversation : conversation // ignore: cast_nullable_to_non_nullable
as List<TutorConversationMessage>,material: null == material ? _self.material : material // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

/// Create a copy of AskContext
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AskSelectionCopyWith<$Res>? get selection {
    if (_self.selection == null) {
    return null;
  }

  return $AskSelectionCopyWith<$Res>(_self.selection!, (value) {
    return _then(_self.copyWith(selection: value));
  });
}
}


/// @nodoc
mixin _$AskSelection {

 String get text; String get contextText; String get source;
/// Create a copy of AskSelection
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AskSelectionCopyWith<AskSelection> get copyWith => _$AskSelectionCopyWithImpl<AskSelection>(this as AskSelection, _$identity);

  /// Serializes this AskSelection to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AskSelection;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AskSelection&&(identical(other.text, _this.text) || other.text == _this.text)&&(identical(other.contextText, _this.contextText) || other.contextText == _this.contextText)&&(identical(other.source, _this.source) || other.source == _this.source));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AskSelection;
  return Object.hash(runtimeType,_this.text,_this.contextText,_this.source);
}

@override
String toString() {
  final _this = this as AskSelection;
  return 'AskSelection(text: ${_this.text}, contextText: ${_this.contextText}, source: ${_this.source})';
}


}

/// @nodoc
abstract mixin class $AskSelectionCopyWith<$Res>  {
  factory $AskSelectionCopyWith(AskSelection value, $Res Function(AskSelection) _then) = _$AskSelectionCopyWithImpl;
@useResult
$Res call({
 String text, String contextText, String source
});




}
/// @nodoc
class _$AskSelectionCopyWithImpl<$Res>
    implements $AskSelectionCopyWith<$Res> {
  _$AskSelectionCopyWithImpl(this._self, this._then);

  final AskSelection _self;
  final $Res Function(AskSelection) _then;

/// Create a copy of AskSelection
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? text = null,Object? contextText = null,Object? source = null,}) {
  return _then(AskSelection(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,contextText: null == contextText ? _self.contextText : contextText // ignore: cast_nullable_to_non_nullable
as String,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [AskSelection].
extension AskSelectionPatterns on AskSelection {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AskSelection value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AskSelection() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AskSelection value)  $default,){
final _that = this;
switch (_that) {
case _AskSelection():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AskSelection value)?  $default,){
final _that = this;
switch (_that) {
case _AskSelection() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String text,  String contextText,  String source)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AskSelection() when $default != null:
return $default(_that.text,_that.contextText,_that.source);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String text,  String contextText,  String source)  $default,) {final _that = this;
switch (_that) {
case _AskSelection():
return $default(_that.text,_that.contextText,_that.source);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String text,  String contextText,  String source)?  $default,) {final _that = this;
switch (_that) {
case _AskSelection() when $default != null:
return $default(_that.text,_that.contextText,_that.source);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AskSelection implements AskSelection {
  const _AskSelection({required this.text, this.contextText = '', this.source = ''});
  factory _AskSelection.fromJson(Map<String, dynamic> json) => _$AskSelectionFromJson(json);

@override final  String text;
@override@JsonKey() final  String contextText;
@override@JsonKey() final  String source;

/// Create a copy of AskSelection
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AskSelectionCopyWith<_AskSelection> get copyWith => __$AskSelectionCopyWithImpl<_AskSelection>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AskSelectionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AskSelection&&(identical(other.text, text) || other.text == text)&&(identical(other.contextText, contextText) || other.contextText == contextText)&&(identical(other.source, source) || other.source == source));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,text,contextText,source);
}

@override
String toString() {
    return 'AskSelection(text: $text, contextText: $contextText, source: $source)';
}


}

/// @nodoc
abstract mixin class _$AskSelectionCopyWith<$Res> implements $AskSelectionCopyWith<$Res> {
  factory _$AskSelectionCopyWith(_AskSelection value, $Res Function(_AskSelection) _then) = __$AskSelectionCopyWithImpl;
@override @useResult
$Res call({
 String text, String contextText, String source
});




}
/// @nodoc
class __$AskSelectionCopyWithImpl<$Res>
    implements _$AskSelectionCopyWith<$Res> {
  __$AskSelectionCopyWithImpl(this._self, this._then);

  final _AskSelection _self;
  final $Res Function(_AskSelection) _then;

/// Create a copy of AskSelection
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? text = null,Object? contextText = null,Object? source = null,}) {
  return _then(_AskSelection(
text: null == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String,contextText: null == contextText ? _self.contextText : contextText // ignore: cast_nullable_to_non_nullable
as String,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$AskKnowledgeState {

 String get knowledgePointId; double get mastery; double get evidenceCount;/// 客户端算的状态（和图谱的颜色一致），写成协议里的 snake_case：learning、due_review……
 String? get status;
/// Create a copy of AskKnowledgeState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AskKnowledgeStateCopyWith<AskKnowledgeState> get copyWith => _$AskKnowledgeStateCopyWithImpl<AskKnowledgeState>(this as AskKnowledgeState, _$identity);

  /// Serializes this AskKnowledgeState to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AskKnowledgeState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AskKnowledgeState&&(identical(other.knowledgePointId, _this.knowledgePointId) || other.knowledgePointId == _this.knowledgePointId)&&(identical(other.mastery, _this.mastery) || other.mastery == _this.mastery)&&(identical(other.evidenceCount, _this.evidenceCount) || other.evidenceCount == _this.evidenceCount)&&(identical(other.status, _this.status) || other.status == _this.status));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AskKnowledgeState;
  return Object.hash(runtimeType,_this.knowledgePointId,_this.mastery,_this.evidenceCount,_this.status);
}

@override
String toString() {
  final _this = this as AskKnowledgeState;
  return 'AskKnowledgeState(knowledgePointId: ${_this.knowledgePointId}, mastery: ${_this.mastery}, evidenceCount: ${_this.evidenceCount}, status: ${_this.status})';
}


}

/// @nodoc
abstract mixin class $AskKnowledgeStateCopyWith<$Res>  {
  factory $AskKnowledgeStateCopyWith(AskKnowledgeState value, $Res Function(AskKnowledgeState) _then) = _$AskKnowledgeStateCopyWithImpl;
@useResult
$Res call({
 String knowledgePointId, double mastery, double evidenceCount, String? status
});




}
/// @nodoc
class _$AskKnowledgeStateCopyWithImpl<$Res>
    implements $AskKnowledgeStateCopyWith<$Res> {
  _$AskKnowledgeStateCopyWithImpl(this._self, this._then);

  final AskKnowledgeState _self;
  final $Res Function(AskKnowledgeState) _then;

/// Create a copy of AskKnowledgeState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? knowledgePointId = null,Object? mastery = null,Object? evidenceCount = null,Object? status = freezed,}) {
  return _then(AskKnowledgeState(
knowledgePointId: null == knowledgePointId ? _self.knowledgePointId : knowledgePointId // ignore: cast_nullable_to_non_nullable
as String,mastery: null == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as double,evidenceCount: null == evidenceCount ? _self.evidenceCount : evidenceCount // ignore: cast_nullable_to_non_nullable
as double,status: freezed == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [AskKnowledgeState].
extension AskKnowledgeStatePatterns on AskKnowledgeState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AskKnowledgeState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AskKnowledgeState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AskKnowledgeState value)  $default,){
final _that = this;
switch (_that) {
case _AskKnowledgeState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AskKnowledgeState value)?  $default,){
final _that = this;
switch (_that) {
case _AskKnowledgeState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String knowledgePointId,  double mastery,  double evidenceCount,  String? status)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AskKnowledgeState() when $default != null:
return $default(_that.knowledgePointId,_that.mastery,_that.evidenceCount,_that.status);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String knowledgePointId,  double mastery,  double evidenceCount,  String? status)  $default,) {final _that = this;
switch (_that) {
case _AskKnowledgeState():
return $default(_that.knowledgePointId,_that.mastery,_that.evidenceCount,_that.status);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String knowledgePointId,  double mastery,  double evidenceCount,  String? status)?  $default,) {final _that = this;
switch (_that) {
case _AskKnowledgeState() when $default != null:
return $default(_that.knowledgePointId,_that.mastery,_that.evidenceCount,_that.status);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AskKnowledgeState implements AskKnowledgeState {
  const _AskKnowledgeState({required this.knowledgePointId, required this.mastery, required this.evidenceCount, this.status});
  factory _AskKnowledgeState.fromJson(Map<String, dynamic> json) => _$AskKnowledgeStateFromJson(json);

@override final  String knowledgePointId;
@override final  double mastery;
@override final  double evidenceCount;
/// 客户端算的状态（和图谱的颜色一致），写成协议里的 snake_case：learning、due_review……
@override final  String? status;

/// Create a copy of AskKnowledgeState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AskKnowledgeStateCopyWith<_AskKnowledgeState> get copyWith => __$AskKnowledgeStateCopyWithImpl<_AskKnowledgeState>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AskKnowledgeStateToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AskKnowledgeState&&(identical(other.knowledgePointId, knowledgePointId) || other.knowledgePointId == knowledgePointId)&&(identical(other.mastery, mastery) || other.mastery == mastery)&&(identical(other.evidenceCount, evidenceCount) || other.evidenceCount == evidenceCount)&&(identical(other.status, status) || other.status == status));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,knowledgePointId,mastery,evidenceCount,status);
}

@override
String toString() {
    return 'AskKnowledgeState(knowledgePointId: $knowledgePointId, mastery: $mastery, evidenceCount: $evidenceCount, status: $status)';
}


}

/// @nodoc
abstract mixin class _$AskKnowledgeStateCopyWith<$Res> implements $AskKnowledgeStateCopyWith<$Res> {
  factory _$AskKnowledgeStateCopyWith(_AskKnowledgeState value, $Res Function(_AskKnowledgeState) _then) = __$AskKnowledgeStateCopyWithImpl;
@override @useResult
$Res call({
 String knowledgePointId, double mastery, double evidenceCount, String? status
});




}
/// @nodoc
class __$AskKnowledgeStateCopyWithImpl<$Res>
    implements _$AskKnowledgeStateCopyWith<$Res> {
  __$AskKnowledgeStateCopyWithImpl(this._self, this._then);

  final _AskKnowledgeState _self;
  final $Res Function(_AskKnowledgeState) _then;

/// Create a copy of AskKnowledgeState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? knowledgePointId = null,Object? mastery = null,Object? evidenceCount = null,Object? status = freezed,}) {
  return _then(_AskKnowledgeState(
knowledgePointId: null == knowledgePointId ? _self.knowledgePointId : knowledgePointId // ignore: cast_nullable_to_non_nullable
as String,mastery: null == mastery ? _self.mastery : mastery // ignore: cast_nullable_to_non_nullable
as double,evidenceCount: null == evidenceCount ? _self.evidenceCount : evidenceCount // ignore: cast_nullable_to_non_nullable
as double,status: freezed == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$AskMistakeSummary {

 String get knowledgePointId; int get count;/// 错因 → 道数（键是 ErrorCause 的名字）。
 Map<String, int> get causes;
/// Create a copy of AskMistakeSummary
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AskMistakeSummaryCopyWith<AskMistakeSummary> get copyWith => _$AskMistakeSummaryCopyWithImpl<AskMistakeSummary>(this as AskMistakeSummary, _$identity);

  /// Serializes this AskMistakeSummary to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AskMistakeSummary;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AskMistakeSummary&&(identical(other.knowledgePointId, _this.knowledgePointId) || other.knowledgePointId == _this.knowledgePointId)&&(identical(other.count, _this.count) || other.count == _this.count)&&const DeepCollectionEquality().equals(other.causes, _this.causes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AskMistakeSummary;
  return Object.hash(runtimeType,_this.knowledgePointId,_this.count,const DeepCollectionEquality().hash(_this.causes));
}

@override
String toString() {
  final _this = this as AskMistakeSummary;
  return 'AskMistakeSummary(knowledgePointId: ${_this.knowledgePointId}, count: ${_this.count}, causes: ${_this.causes})';
}


}

/// @nodoc
abstract mixin class $AskMistakeSummaryCopyWith<$Res>  {
  factory $AskMistakeSummaryCopyWith(AskMistakeSummary value, $Res Function(AskMistakeSummary) _then) = _$AskMistakeSummaryCopyWithImpl;
@useResult
$Res call({
 String knowledgePointId, int count, Map<String, int> causes
});




}
/// @nodoc
class _$AskMistakeSummaryCopyWithImpl<$Res>
    implements $AskMistakeSummaryCopyWith<$Res> {
  _$AskMistakeSummaryCopyWithImpl(this._self, this._then);

  final AskMistakeSummary _self;
  final $Res Function(AskMistakeSummary) _then;

/// Create a copy of AskMistakeSummary
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? knowledgePointId = null,Object? count = null,Object? causes = null,}) {
  return _then(AskMistakeSummary(
knowledgePointId: null == knowledgePointId ? _self.knowledgePointId : knowledgePointId // ignore: cast_nullable_to_non_nullable
as String,count: null == count ? _self.count : count // ignore: cast_nullable_to_non_nullable
as int,causes: null == causes ? _self.causes : causes // ignore: cast_nullable_to_non_nullable
as Map<String, int>,
  ));
}

}


/// Adds pattern-matching-related methods to [AskMistakeSummary].
extension AskMistakeSummaryPatterns on AskMistakeSummary {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AskMistakeSummary value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AskMistakeSummary() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AskMistakeSummary value)  $default,){
final _that = this;
switch (_that) {
case _AskMistakeSummary():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AskMistakeSummary value)?  $default,){
final _that = this;
switch (_that) {
case _AskMistakeSummary() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String knowledgePointId,  int count,  Map<String, int> causes)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AskMistakeSummary() when $default != null:
return $default(_that.knowledgePointId,_that.count,_that.causes);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String knowledgePointId,  int count,  Map<String, int> causes)  $default,) {final _that = this;
switch (_that) {
case _AskMistakeSummary():
return $default(_that.knowledgePointId,_that.count,_that.causes);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String knowledgePointId,  int count,  Map<String, int> causes)?  $default,) {final _that = this;
switch (_that) {
case _AskMistakeSummary() when $default != null:
return $default(_that.knowledgePointId,_that.count,_that.causes);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AskMistakeSummary implements AskMistakeSummary {
  const _AskMistakeSummary({required this.knowledgePointId, required this.count,  Map<String, int> causes = const <String, int>{}}): _causes = causes;
  factory _AskMistakeSummary.fromJson(Map<String, dynamic> json) => _$AskMistakeSummaryFromJson(json);

@override final  String knowledgePointId;
@override final  int count;
/// 错因 → 道数（键是 ErrorCause 的名字）。
 final  Map<String, int> _causes;
/// 错因 → 道数（键是 ErrorCause 的名字）。
@override@JsonKey() Map<String, int> get causes {
  if (_causes is EqualUnmodifiableMapView) return _causes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(_causes);
}


/// Create a copy of AskMistakeSummary
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AskMistakeSummaryCopyWith<_AskMistakeSummary> get copyWith => __$AskMistakeSummaryCopyWithImpl<_AskMistakeSummary>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AskMistakeSummaryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AskMistakeSummary&&(identical(other.knowledgePointId, knowledgePointId) || other.knowledgePointId == knowledgePointId)&&(identical(other.count, count) || other.count == count)&&const DeepCollectionEquality().equals(other.causes, _causes));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,knowledgePointId,count,const DeepCollectionEquality().hash(_causes));
}

@override
String toString() {
    return 'AskMistakeSummary(knowledgePointId: $knowledgePointId, count: $count, causes: $causes)';
}


}

/// @nodoc
abstract mixin class _$AskMistakeSummaryCopyWith<$Res> implements $AskMistakeSummaryCopyWith<$Res> {
  factory _$AskMistakeSummaryCopyWith(_AskMistakeSummary value, $Res Function(_AskMistakeSummary) _then) = __$AskMistakeSummaryCopyWithImpl;
@override @useResult
$Res call({
 String knowledgePointId, int count, Map<String, int> causes
});




}
/// @nodoc
class __$AskMistakeSummaryCopyWithImpl<$Res>
    implements _$AskMistakeSummaryCopyWith<$Res> {
  __$AskMistakeSummaryCopyWithImpl(this._self, this._then);

  final _AskMistakeSummary _self;
  final $Res Function(_AskMistakeSummary) _then;

/// Create a copy of AskMistakeSummary
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? knowledgePointId = null,Object? count = null,Object? causes = null,}) {
  return _then(_AskMistakeSummary(
knowledgePointId: null == knowledgePointId ? _self.knowledgePointId : knowledgePointId // ignore: cast_nullable_to_non_nullable
as String,count: null == count ? _self.count : count // ignore: cast_nullable_to_non_nullable
as int,causes: null == causes ? _self._causes : causes // ignore: cast_nullable_to_non_nullable
as Map<String, int>,
  ));
}


}

// dart format on
