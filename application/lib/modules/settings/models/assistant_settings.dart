class AssistantSettings {
  AssistantSettings.fromJson(Map<String, dynamic> json)
    : enabled = json['enabled'] as bool,
      assistantName = json['assistantName'] as String,
      status = json['status'] as String,
      instructions = json['instructions'] as String,
      tone = json['tone'] as String,
      answerAfterSeconds = (json['answerAfterSeconds'] as num).toInt(),
      languages = (json['languages'] as List<dynamic>).cast<String>();

  final bool enabled;
  final String assistantName;
  final String status;
  final String instructions;
  final String tone;
  final int answerAfterSeconds;
  final List<String> languages;
}
