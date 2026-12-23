import '../models/ai_media_models.dart';
import 'api_service.dart';

/// AI Studio (/api/v1/ai-media). Making an image uses AI credits, but only
/// when the image AI really produced one.
class AiMediaService {
  AiMediaService._();

  static final _api = ApiService.instance;

  /// "?location=..." for a chosen location, else nothing (the server then uses
  /// the account's main one).
  static String _scope(String? locationId) =>
      locationId == null ? '' : '?location=$locationId';

  /// The latest images (up to 100) of a location.
  static Future<List<AiMedia>> list({String? locationId}) async =>
      aiMediaList(await _api.get('/ai-media${_scope(locationId)}'));

  /// An image idea and a caption written for the business, for a post
  /// [theme] (see kAiThemes; empty or null lets the AI choose). Free.
  static Future<AiSuggestion> suggest({
    String? theme,
    String? locationId,
  }) async {
    final res = await _api.post(
      '/ai-media/suggest${_scope(locationId)}',
      body: {if (theme != null && theme.isNotEmpty) 'theme': theme},
      timeout: kAiTimeout,
    );
    return AiSuggestion.fromJson(res);
  }

  /// Makes an image from [prompt]. With [reference] (a photo as bytes) the AI
  /// builds on that photo. The file name's ending (jpg, png or webp) must match
  /// the picture, because the server checks it.
  static Future<AiMediaResult> generate(
    String prompt, {
    List<int>? reference,
    String referenceName = 'reference.jpg',
    String? locationId,
  }) async {
    final res = reference == null
        ? await _api.post(
            '/ai-media${_scope(locationId)}',
            body: {'prompt': prompt},
            timeout: kAiTimeout,
          )
        : await _api.upload(
            '/ai-media${_scope(locationId)}',
            field: 'image',
            bytes: reference,
            filename: referenceName,
            fields: {'prompt': prompt},
          );
    return AiMediaResult.fromJson(res);
  }

  static Future<void> delete(String id) async => _api.delete('/ai-media/$id');
}
