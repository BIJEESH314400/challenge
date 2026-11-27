import 'package:equatable/equatable.dart';

import '../../../core/model/user_model.dart';

class HomeState extends Equatable {
  final UserModel? user;
  final bool loggedOut;

  const HomeState({this.user, this.loggedOut = false});

  HomeState copyWith({UserModel? user, bool? loggedOut}) {
    return HomeState(
      user: user ?? this.user,
      loggedOut: loggedOut ?? this.loggedOut,
    );
  }

  @override
  List<Object?> get props => [user, loggedOut];
}
