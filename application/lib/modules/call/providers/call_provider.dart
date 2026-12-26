import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../constants/api_constants.dart';
import '../../../services/api_service.dart';
import '../../../services/call_audio_service.dart';
import '../../../services/call_socket_service.dart';
import '../models/call.dart';

class CallRepository {
  Future<(Call, RoomAccess)> startCall(String email) async => _withRoom(
    await ApiService.dio.post(ApiConstants.calls, data: {'email': email}),
  );

  Future<(Call, RoomAccess)> answer(String id) async =>
      _withRoom(await ApiService.dio.post(ApiConstants.answerCall(id)));

  Future<Call> getCall(String id) async {
    final response = await ApiService.dio.get(ApiConstants.call(id));
    return Call.fromJson(response.data['call']);
  }

  Future<void> decline(String id) =>
      ApiService.dio.post(ApiConstants.declineCall(id));

  Future<void> endCall(String id) =>
      ApiService.dio.post(ApiConstants.endCall(id));

  (Call, RoomAccess) _withRoom(Response<dynamic> response) => (
    Call.fromJson(response.data['call']),
    RoomAccess.fromJson(response.data['livekit']),
  );
}

final callProvider = Provider((ref) => CallRepository());

/// Makes a fresh audio connection for each call.
final callAudioProvider = Provider<CallAudio Function()>(
  (ref) => LiveKitAudio.new,
);

/// Open while the home screen is, and shared with the call screen.
final callSocketProvider = Provider.autoDispose<CallSocket>((ref) {
  final socket = CallSocketService();
  ref.onDispose(socket.close);
  return socket;
});
