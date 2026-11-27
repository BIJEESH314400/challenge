import 'package:equatable/equatable.dart';

/// Shared state used by simple load/submit cubits (same pattern as reference).
abstract class APIState extends Equatable {
  const APIState();

  @override
  List<Object?> get props => [];
}

class ApiInitial extends APIState {}

class ApiLoading extends APIState {}

class ApiSuccess<T> extends APIState {
  final T data;
  const ApiSuccess(this.data);

  @override
  List<Object?> get props => [data];
}

class ApiFailure extends APIState {
  final String error;
  final String errorCode;
  const ApiFailure(this.error, this.errorCode);

  @override
  List<Object?> get props => [error, errorCode];
}
