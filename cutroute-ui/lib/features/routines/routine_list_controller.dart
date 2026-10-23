import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'routine_models.dart';
import 'routine_repository.dart';

class RoutineListController extends AsyncNotifier<List<Routine>> {
  @override
  FutureOr<List<Routine>> build() async {
    final repo = ref.watch(routineRepositoryProvider);
    return repo.list();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(routineRepositoryProvider);
      return repo.list();
    });
  }
}

final routineListControllerProvider =
    AsyncNotifierProvider<RoutineListController, List<Routine>>(
      RoutineListController.new,
    );
