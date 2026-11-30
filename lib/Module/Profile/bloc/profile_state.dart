import 'package:equatable/equatable.dart';

import '../../../core/model/user_model.dart';

class ProfileState extends Equatable {
  final UserModel? user;
  final bool isLoggingOut;
  final bool loggedOut;

  /// Inspections saved by this user (local database).
  final int inspectionsDone;

  /// Findings raised by this user (local database).
  final int findingsRaised;

  /// True until the two counts above have been loaded.
  final bool loadingStats;

  const ProfileState({
    this.user,
    this.isLoggingOut = false,
    this.loggedOut = false,
    this.inspectionsDone = 0,
    this.findingsRaised = 0,
    this.loadingStats = true,
  });

  ProfileState copyWith({
    bool? isLoggingOut,
    bool? loggedOut,
    int? inspectionsDone,
    int? findingsRaised,
    bool? loadingStats,
  }) {
    return ProfileState(
      user: user,
      isLoggingOut: isLoggingOut ?? this.isLoggingOut,
      loggedOut: loggedOut ?? this.loggedOut,
      inspectionsDone: inspectionsDone ?? this.inspectionsDone,
      findingsRaised: findingsRaised ?? this.findingsRaised,
      loadingStats: loadingStats ?? this.loadingStats,
    );
  }

  @override
  List<Object?> get props =>
      [user, isLoggingOut, loggedOut, inspectionsDone, findingsRaised, loadingStats];
}
