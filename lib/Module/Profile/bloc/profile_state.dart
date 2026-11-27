import 'package:equatable/equatable.dart';

import '../../../core/model/user_model.dart';

class ProfileState extends Equatable {
  final UserModel? user;
  final bool isLoggingOut;
  final bool loggedOut;

  const ProfileState({
    this.user,
    this.isLoggingOut = false,
    this.loggedOut = false,
  });

  ProfileState copyWith({bool? isLoggingOut, bool? loggedOut}) {
    return ProfileState(
      user: user,
      isLoggingOut: isLoggingOut ?? this.isLoggingOut,
      loggedOut: loggedOut ?? this.loggedOut,
    );
  }

  @override
  List<Object?> get props => [user, isLoggingOut, loggedOut];
}
