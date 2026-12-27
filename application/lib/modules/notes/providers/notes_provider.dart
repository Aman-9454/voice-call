import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../constants/api_constants.dart';
import '../../../services/api_service.dart';
import '../models/note.dart';

class NotesRepository {
  Future<List<Note>> load() async {
    final response = await ApiService.dio.get(ApiConstants.notes);
    return [for (final n in response.data['notes']) Note.fromJson(n)];
  }
}

final notesProvider = Provider((ref) => NotesRepository());
