import 'dart:math';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/data/profile_repository.dart';
import 'classroom_storage.dart';

class DiscoveredRooms {
  const DiscoveredRooms({required this.seat, required this.rooms});
  final String seat;
  final List<cp.JoinLink> rooms;
}

final classroomDiscoveryProvider = FutureProvider<DiscoveredRooms?>((
  ref,
) async {
  final profile = ref.watch(currentProfileProvider);
  final remote = ref.watch(serviceModeProvider) == ServiceMode.remote;
  if (!remote ||
      profile == null ||
      profile.schoolName.trim().isEmpty ||
      profile.className.trim().isEmpty) {
    return null;
  }
  final dio = ref.watch(dioProvider);
  final storage = ref.watch(classroomStorageProvider);
  final device = await storage.installId(Random.secure());
  final response = await dio.post<Map<String, dynamic>>(
    '/v1/classroom/discovery/presence',
    data: {
      'deviceId': device,
      'school': profile.schoolName,
      'grade': profile.grade.name,
      'className': profile.className,
      'name': profile.nickname,
      'seat': profile.classroomSeat,
    },
  );
  final data = response.data!;
  return DiscoveredRooms(
    seat: data['seat'] as String,
    rooms: [
      for (final room in data['rooms'] as List<dynamic>)
        ?cp.JoinLink.parse((room as Map<String, dynamic>)['link'] as String),
    ],
  );
});
