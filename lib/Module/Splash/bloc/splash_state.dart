import 'package:equatable/equatable.dart';

import '../model/splash_model.dart';

enum SplashStatus { loading, completed }

class SplashState extends Equatable {
  final SplashStatus status;

  /// 0.0 - 1.0, drives the progress bar.
  final double progress;

  /// Set when [status] is [SplashStatus.completed].
  final SplashDestination? destination;

  const SplashState({
    this.status = SplashStatus.loading,
    this.progress = 0,
    this.destination,
  });

  SplashState copyWith({
    SplashStatus? status,
    double? progress,
    SplashDestination? destination,
  }) {
    return SplashState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      destination: destination ?? this.destination,
    );
  }

  @override
  List<Object?> get props => [status, progress, destination];
}
