import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/config.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../Repository/splash_repository.dart';
import '../model/splash_model.dart';
import 'splash_state.dart';

/// ViewModel for the splash: runs the start-up check and drives progress.
class SplashCubit extends Cubit<SplashState> {
  SplashCubit({
    SplashRepository? repository,
    Duration minDuration = Config.splashMinDuration,
  })  : _repository = repository ?? getIt<SplashRepository>(),
        _minDuration = minDuration,
        super(const SplashState());

  final SplashRepository _repository;
  final Duration _minDuration;
  Timer? _ticker;

  static const Duration _tick = Duration(milliseconds: 40);

  Future<void> start() async {
    final Stopwatch watch = Stopwatch()..start();

    // Progress bar runs for at least [_minDuration] (caps at 95% until done).
    _ticker = Timer.periodic(_tick, (_) {
      if (isClosed) return;
      final double t =
          watch.elapsedMilliseconds / _minDuration.inMilliseconds;
      emit(state.copyWith(progress: t.clamp(0.0, 0.95)));
    });

    final results = await Future.wait([
      _repository.checkSession(),
      Future<void>.delayed(_minDuration),
    ]);

    _ticker?.cancel();
    if (isClosed) return;

    final SplashModel model = results.first as SplashModel;
    emit(state.copyWith(
      status: SplashStatus.completed,
      progress: 1,
      destination: model.destination,
    ));
  }

  @override
  Future<void> close() {
    _ticker?.cancel();
    return super.close();
  }
}
