import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:vanguard_mobile/data/model/announcement/announcement.dart';
import 'package:vanguard_mobile/data/service/interface/announcement/i_announcement_service.dart';

class AnnouncementState {
  const AnnouncementState({
    this.announcements = const [],
    this.isLoading = false,
    this.error,
  });

  final List<Announcement> announcements;
  final bool isLoading;
  final String? error;

  AnnouncementState copyWith({
    List<Announcement>? announcements,
    bool? isLoading,
    String? error,
  }) {
    return AnnouncementState(
      announcements: announcements ?? this.announcements,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class AnnouncementCubit extends Cubit<AnnouncementState> {
  AnnouncementCubit(this._service) : super(const AnnouncementState());

  final IAnnouncementService _service;

  Future<void> loadAnnouncements() async {
    emit(state.copyWith(isLoading: true, error: null));
    try {
      final list = await _service.fetchActive();
      emit(state.copyWith(announcements: list, isLoading: false));
    } catch (e) {
      emit(state.copyWith(isLoading: false, error: e.toString()));
    }
  }
}
