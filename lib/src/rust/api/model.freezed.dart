// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$BackupError {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackupError);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackupError()';
}


}

/// @nodoc
class $BackupErrorCopyWith<$Res>  {
$BackupErrorCopyWith(BackupError _, $Res Function(BackupError) __);
}


/// Adds pattern-matching-related methods to [BackupError].
extension BackupErrorPatterns on BackupError {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( BackupError_InvalidJson value)?  invalidJson,TResult Function( BackupError_WrongFormat value)?  wrongFormat,TResult Function( BackupError_UnsupportedVersion value)?  unsupportedVersion,TResult Function( BackupError_InvalidField value)?  invalidField,required TResult orElse(),}){
final _that = this;
switch (_that) {
case BackupError_InvalidJson() when invalidJson != null:
return invalidJson(_that);case BackupError_WrongFormat() when wrongFormat != null:
return wrongFormat(_that);case BackupError_UnsupportedVersion() when unsupportedVersion != null:
return unsupportedVersion(_that);case BackupError_InvalidField() when invalidField != null:
return invalidField(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( BackupError_InvalidJson value)  invalidJson,required TResult Function( BackupError_WrongFormat value)  wrongFormat,required TResult Function( BackupError_UnsupportedVersion value)  unsupportedVersion,required TResult Function( BackupError_InvalidField value)  invalidField,}){
final _that = this;
switch (_that) {
case BackupError_InvalidJson():
return invalidJson(_that);case BackupError_WrongFormat():
return wrongFormat(_that);case BackupError_UnsupportedVersion():
return unsupportedVersion(_that);case BackupError_InvalidField():
return invalidField(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( BackupError_InvalidJson value)?  invalidJson,TResult? Function( BackupError_WrongFormat value)?  wrongFormat,TResult? Function( BackupError_UnsupportedVersion value)?  unsupportedVersion,TResult? Function( BackupError_InvalidField value)?  invalidField,}){
final _that = this;
switch (_that) {
case BackupError_InvalidJson() when invalidJson != null:
return invalidJson(_that);case BackupError_WrongFormat() when wrongFormat != null:
return wrongFormat(_that);case BackupError_UnsupportedVersion() when unsupportedVersion != null:
return unsupportedVersion(_that);case BackupError_InvalidField() when invalidField != null:
return invalidField(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( String message)?  invalidJson,TResult Function()?  wrongFormat,TResult Function( int version)?  unsupportedVersion,TResult Function( String path,  String message)?  invalidField,required TResult orElse(),}) {final _that = this;
switch (_that) {
case BackupError_InvalidJson() when invalidJson != null:
return invalidJson(_that.message);case BackupError_WrongFormat() when wrongFormat != null:
return wrongFormat();case BackupError_UnsupportedVersion() when unsupportedVersion != null:
return unsupportedVersion(_that.version);case BackupError_InvalidField() when invalidField != null:
return invalidField(_that.path,_that.message);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( String message)  invalidJson,required TResult Function()  wrongFormat,required TResult Function( int version)  unsupportedVersion,required TResult Function( String path,  String message)  invalidField,}) {final _that = this;
switch (_that) {
case BackupError_InvalidJson():
return invalidJson(_that.message);case BackupError_WrongFormat():
return wrongFormat();case BackupError_UnsupportedVersion():
return unsupportedVersion(_that.version);case BackupError_InvalidField():
return invalidField(_that.path,_that.message);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( String message)?  invalidJson,TResult? Function()?  wrongFormat,TResult? Function( int version)?  unsupportedVersion,TResult? Function( String path,  String message)?  invalidField,}) {final _that = this;
switch (_that) {
case BackupError_InvalidJson() when invalidJson != null:
return invalidJson(_that.message);case BackupError_WrongFormat() when wrongFormat != null:
return wrongFormat();case BackupError_UnsupportedVersion() when unsupportedVersion != null:
return unsupportedVersion(_that.version);case BackupError_InvalidField() when invalidField != null:
return invalidField(_that.path,_that.message);case _:
  return null;

}
}

}

/// @nodoc


class BackupError_InvalidJson extends BackupError {
  const BackupError_InvalidJson({required this.message}): super._();
  

 final  String message;

/// Create a copy of BackupError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BackupError_InvalidJsonCopyWith<BackupError_InvalidJson> get copyWith => _$BackupError_InvalidJsonCopyWithImpl<BackupError_InvalidJson>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackupError_InvalidJson&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode {
    return Object.hash(runtimeType,message);
}

@override
String toString() {
    return 'BackupError.invalidJson(message: $message)';
}


}

/// @nodoc
abstract mixin class $BackupError_InvalidJsonCopyWith<$Res> implements $BackupErrorCopyWith<$Res> {
  factory $BackupError_InvalidJsonCopyWith(BackupError_InvalidJson value, $Res Function(BackupError_InvalidJson) _then) = _$BackupError_InvalidJsonCopyWithImpl;
@useResult
$Res call({
 String message
});




}
/// @nodoc
class _$BackupError_InvalidJsonCopyWithImpl<$Res>
    implements $BackupError_InvalidJsonCopyWith<$Res> {
  _$BackupError_InvalidJsonCopyWithImpl(this._self, this._then);

  final BackupError_InvalidJson _self;
  final $Res Function(BackupError_InvalidJson) _then;

/// Create a copy of BackupError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? message = null,}) {
  return _then(BackupError_InvalidJson(
message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class BackupError_WrongFormat extends BackupError {
  const BackupError_WrongFormat(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackupError_WrongFormat);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'BackupError.wrongFormat()';
}


}




/// @nodoc


class BackupError_UnsupportedVersion extends BackupError {
  const BackupError_UnsupportedVersion({required this.version}): super._();
  

 final  int version;

/// Create a copy of BackupError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BackupError_UnsupportedVersionCopyWith<BackupError_UnsupportedVersion> get copyWith => _$BackupError_UnsupportedVersionCopyWithImpl<BackupError_UnsupportedVersion>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackupError_UnsupportedVersion&&(identical(other.version, version) || other.version == version));
}


@override
int get hashCode {
    return Object.hash(runtimeType,version);
}

@override
String toString() {
    return 'BackupError.unsupportedVersion(version: $version)';
}


}

/// @nodoc
abstract mixin class $BackupError_UnsupportedVersionCopyWith<$Res> implements $BackupErrorCopyWith<$Res> {
  factory $BackupError_UnsupportedVersionCopyWith(BackupError_UnsupportedVersion value, $Res Function(BackupError_UnsupportedVersion) _then) = _$BackupError_UnsupportedVersionCopyWithImpl;
@useResult
$Res call({
 int version
});




}
/// @nodoc
class _$BackupError_UnsupportedVersionCopyWithImpl<$Res>
    implements $BackupError_UnsupportedVersionCopyWith<$Res> {
  _$BackupError_UnsupportedVersionCopyWithImpl(this._self, this._then);

  final BackupError_UnsupportedVersion _self;
  final $Res Function(BackupError_UnsupportedVersion) _then;

/// Create a copy of BackupError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? version = null,}) {
  return _then(BackupError_UnsupportedVersion(
version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

/// @nodoc


class BackupError_InvalidField extends BackupError {
  const BackupError_InvalidField({required this.path, required this.message}): super._();
  

 final  String path;
 final  String message;

/// Create a copy of BackupError
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BackupError_InvalidFieldCopyWith<BackupError_InvalidField> get copyWith => _$BackupError_InvalidFieldCopyWithImpl<BackupError_InvalidField>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is BackupError_InvalidField&&(identical(other.path, path) || other.path == path)&&(identical(other.message, message) || other.message == message));
}


@override
int get hashCode {
    return Object.hash(runtimeType,path,message);
}

@override
String toString() {
    return 'BackupError.invalidField(path: $path, message: $message)';
}


}

/// @nodoc
abstract mixin class $BackupError_InvalidFieldCopyWith<$Res> implements $BackupErrorCopyWith<$Res> {
  factory $BackupError_InvalidFieldCopyWith(BackupError_InvalidField value, $Res Function(BackupError_InvalidField) _then) = _$BackupError_InvalidFieldCopyWithImpl;
@useResult
$Res call({
 String path, String message
});




}
/// @nodoc
class _$BackupError_InvalidFieldCopyWithImpl<$Res>
    implements $BackupError_InvalidFieldCopyWith<$Res> {
  _$BackupError_InvalidFieldCopyWithImpl(this._self, this._then);

  final BackupError_InvalidField _self;
  final $Res Function(BackupError_InvalidField) _then;

/// Create a copy of BackupError
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? path = null,Object? message = null,}) {
  return _then(BackupError_InvalidField(
path: null == path ? _self.path : path // ignore: cast_nullable_to_non_nullable
as String,message: null == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc
mixin _$Suggestion {





@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Suggestion);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'Suggestion()';
}


}

/// @nodoc
class $SuggestionCopyWith<$Res>  {
$SuggestionCopyWith(Suggestion _, $Res Function(Suggestion) __);
}


/// Adds pattern-matching-related methods to [Suggestion].
extension SuggestionPatterns on Suggestion {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( Suggestion_NoData value)?  noData,TResult Function( Suggestion_Hold value)?  hold,TResult Function( Suggestion_Increase value)?  increase,TResult Function( Suggestion_Deload value)?  deload,required TResult orElse(),}){
final _that = this;
switch (_that) {
case Suggestion_NoData() when noData != null:
return noData(_that);case Suggestion_Hold() when hold != null:
return hold(_that);case Suggestion_Increase() when increase != null:
return increase(_that);case Suggestion_Deload() when deload != null:
return deload(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( Suggestion_NoData value)  noData,required TResult Function( Suggestion_Hold value)  hold,required TResult Function( Suggestion_Increase value)  increase,required TResult Function( Suggestion_Deload value)  deload,}){
final _that = this;
switch (_that) {
case Suggestion_NoData():
return noData(_that);case Suggestion_Hold():
return hold(_that);case Suggestion_Increase():
return increase(_that);case Suggestion_Deload():
return deload(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( Suggestion_NoData value)?  noData,TResult? Function( Suggestion_Hold value)?  hold,TResult? Function( Suggestion_Increase value)?  increase,TResult? Function( Suggestion_Deload value)?  deload,}){
final _that = this;
switch (_that) {
case Suggestion_NoData() when noData != null:
return noData(_that);case Suggestion_Hold() when hold != null:
return hold(_that);case Suggestion_Increase() when increase != null:
return increase(_that);case Suggestion_Deload() when deload != null:
return deload(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function()?  noData,TResult Function( double weightKg,  String reason)?  hold,TResult Function( double fromKg,  double toKg,  String reason)?  increase,TResult Function( double toKg,  int sets,  String reason)?  deload,required TResult orElse(),}) {final _that = this;
switch (_that) {
case Suggestion_NoData() when noData != null:
return noData();case Suggestion_Hold() when hold != null:
return hold(_that.weightKg,_that.reason);case Suggestion_Increase() when increase != null:
return increase(_that.fromKg,_that.toKg,_that.reason);case Suggestion_Deload() when deload != null:
return deload(_that.toKg,_that.sets,_that.reason);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function()  noData,required TResult Function( double weightKg,  String reason)  hold,required TResult Function( double fromKg,  double toKg,  String reason)  increase,required TResult Function( double toKg,  int sets,  String reason)  deload,}) {final _that = this;
switch (_that) {
case Suggestion_NoData():
return noData();case Suggestion_Hold():
return hold(_that.weightKg,_that.reason);case Suggestion_Increase():
return increase(_that.fromKg,_that.toKg,_that.reason);case Suggestion_Deload():
return deload(_that.toKg,_that.sets,_that.reason);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function()?  noData,TResult? Function( double weightKg,  String reason)?  hold,TResult? Function( double fromKg,  double toKg,  String reason)?  increase,TResult? Function( double toKg,  int sets,  String reason)?  deload,}) {final _that = this;
switch (_that) {
case Suggestion_NoData() when noData != null:
return noData();case Suggestion_Hold() when hold != null:
return hold(_that.weightKg,_that.reason);case Suggestion_Increase() when increase != null:
return increase(_that.fromKg,_that.toKg,_that.reason);case Suggestion_Deload() when deload != null:
return deload(_that.toKg,_that.sets,_that.reason);case _:
  return null;

}
}

}

/// @nodoc


class Suggestion_NoData extends Suggestion {
  const Suggestion_NoData(): super._();
  






@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Suggestion_NoData);
}


@override
int get hashCode => runtimeType.hashCode;

@override
String toString() {
    return 'Suggestion.noData()';
}


}




/// @nodoc


class Suggestion_Hold extends Suggestion {
  const Suggestion_Hold({required this.weightKg, required this.reason}): super._();
  

 final  double weightKg;
 final  String reason;

/// Create a copy of Suggestion
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$Suggestion_HoldCopyWith<Suggestion_Hold> get copyWith => _$Suggestion_HoldCopyWithImpl<Suggestion_Hold>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Suggestion_Hold&&(identical(other.weightKg, weightKg) || other.weightKg == weightKg)&&(identical(other.reason, reason) || other.reason == reason));
}


@override
int get hashCode {
    return Object.hash(runtimeType,weightKg,reason);
}

@override
String toString() {
    return 'Suggestion.hold(weightKg: $weightKg, reason: $reason)';
}


}

/// @nodoc
abstract mixin class $Suggestion_HoldCopyWith<$Res> implements $SuggestionCopyWith<$Res> {
  factory $Suggestion_HoldCopyWith(Suggestion_Hold value, $Res Function(Suggestion_Hold) _then) = _$Suggestion_HoldCopyWithImpl;
@useResult
$Res call({
 double weightKg, String reason
});




}
/// @nodoc
class _$Suggestion_HoldCopyWithImpl<$Res>
    implements $Suggestion_HoldCopyWith<$Res> {
  _$Suggestion_HoldCopyWithImpl(this._self, this._then);

  final Suggestion_Hold _self;
  final $Res Function(Suggestion_Hold) _then;

/// Create a copy of Suggestion
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? weightKg = null,Object? reason = null,}) {
  return _then(Suggestion_Hold(
weightKg: null == weightKg ? _self.weightKg : weightKg // ignore: cast_nullable_to_non_nullable
as double,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class Suggestion_Increase extends Suggestion {
  const Suggestion_Increase({required this.fromKg, required this.toKg, required this.reason}): super._();
  

 final  double fromKg;
 final  double toKg;
 final  String reason;

/// Create a copy of Suggestion
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$Suggestion_IncreaseCopyWith<Suggestion_Increase> get copyWith => _$Suggestion_IncreaseCopyWithImpl<Suggestion_Increase>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Suggestion_Increase&&(identical(other.fromKg, fromKg) || other.fromKg == fromKg)&&(identical(other.toKg, toKg) || other.toKg == toKg)&&(identical(other.reason, reason) || other.reason == reason));
}


@override
int get hashCode {
    return Object.hash(runtimeType,fromKg,toKg,reason);
}

@override
String toString() {
    return 'Suggestion.increase(fromKg: $fromKg, toKg: $toKg, reason: $reason)';
}


}

/// @nodoc
abstract mixin class $Suggestion_IncreaseCopyWith<$Res> implements $SuggestionCopyWith<$Res> {
  factory $Suggestion_IncreaseCopyWith(Suggestion_Increase value, $Res Function(Suggestion_Increase) _then) = _$Suggestion_IncreaseCopyWithImpl;
@useResult
$Res call({
 double fromKg, double toKg, String reason
});




}
/// @nodoc
class _$Suggestion_IncreaseCopyWithImpl<$Res>
    implements $Suggestion_IncreaseCopyWith<$Res> {
  _$Suggestion_IncreaseCopyWithImpl(this._self, this._then);

  final Suggestion_Increase _self;
  final $Res Function(Suggestion_Increase) _then;

/// Create a copy of Suggestion
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? fromKg = null,Object? toKg = null,Object? reason = null,}) {
  return _then(Suggestion_Increase(
fromKg: null == fromKg ? _self.fromKg : fromKg // ignore: cast_nullable_to_non_nullable
as double,toKg: null == toKg ? _self.toKg : toKg // ignore: cast_nullable_to_non_nullable
as double,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

/// @nodoc


class Suggestion_Deload extends Suggestion {
  const Suggestion_Deload({required this.toKg, required this.sets, required this.reason}): super._();
  

 final  double toKg;
 final  int sets;
 final  String reason;

/// Create a copy of Suggestion
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$Suggestion_DeloadCopyWith<Suggestion_Deload> get copyWith => _$Suggestion_DeloadCopyWithImpl<Suggestion_Deload>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is Suggestion_Deload&&(identical(other.toKg, toKg) || other.toKg == toKg)&&(identical(other.sets, sets) || other.sets == sets)&&(identical(other.reason, reason) || other.reason == reason));
}


@override
int get hashCode {
    return Object.hash(runtimeType,toKg,sets,reason);
}

@override
String toString() {
    return 'Suggestion.deload(toKg: $toKg, sets: $sets, reason: $reason)';
}


}

/// @nodoc
abstract mixin class $Suggestion_DeloadCopyWith<$Res> implements $SuggestionCopyWith<$Res> {
  factory $Suggestion_DeloadCopyWith(Suggestion_Deload value, $Res Function(Suggestion_Deload) _then) = _$Suggestion_DeloadCopyWithImpl;
@useResult
$Res call({
 double toKg, int sets, String reason
});




}
/// @nodoc
class _$Suggestion_DeloadCopyWithImpl<$Res>
    implements $Suggestion_DeloadCopyWith<$Res> {
  _$Suggestion_DeloadCopyWithImpl(this._self, this._then);

  final Suggestion_Deload _self;
  final $Res Function(Suggestion_Deload) _then;

/// Create a copy of Suggestion
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') $Res call({Object? toKg = null,Object? sets = null,Object? reason = null,}) {
  return _then(Suggestion_Deload(
toKg: null == toKg ? _self.toKg : toKg // ignore: cast_nullable_to_non_nullable
as double,sets: null == sets ? _self.sets : sets // ignore: cast_nullable_to_non_nullable
as int,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
