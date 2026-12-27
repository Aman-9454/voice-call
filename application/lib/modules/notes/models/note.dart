/// What the assistant wrote down from one call.
class Note {
  Note.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      callerName = json['callerName'] as String,
      summary = json['summary'] as String,
      reason = json['reason'] as String? ?? '',
      urgency = json['urgency'] as String? ?? 'normal',
      callbackTime = json['callbackTime'] as String? ?? '',
      actionItems = List<String>.from(json['actionItems'] as List? ?? []),
      transcript = [
        for (final line in json['transcript'] as List? ?? [])
          (speaker: line['speaker'] as String, text: line['text'] as String),
      ],
      createdAt = DateTime.parse(json['createdAt'] as String).toLocal();

  final String id;
  final String callerName;
  final String summary;
  final String reason;
  final String urgency;
  final String callbackTime;
  final List<String> actionItems;
  final List<({String speaker, String text})> transcript;
  final DateTime createdAt;
}
