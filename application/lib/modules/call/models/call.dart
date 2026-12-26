class Call {
  Call.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      status = json['status'] as String,
      callerName = json['caller']['name'] as String,
      calleeName = json['callee']['name'] as String;

  final String id;
  final String status;
  final String callerName;
  final String calleeName;

  bool get isOver => status == 'missed' || status == 'completed';

  /// Nobody picked up, so the other person's assistant is taking the call.
  bool get withAssistant => status == 'assistant';
}

/// What the app needs to join a call's audio room.
class RoomAccess {
  RoomAccess.fromJson(Map<String, dynamic> json)
    : url = json['url'] as String,
      token = json['token'] as String;

  final String url;
  final String token;
}
