import '../models/models.dart';
import '../services/api_client.dart';

/// Repository for the real-time text & photo In-App Messenger.
class MessengerRepository {
  MessengerRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;

  Future<
    ({
      List<ChatConversationModel> conversations,
      int totalUnread,
      MessengerConfigModel config,
    })
  >
  fetchInbox({String? search, bool includeArchived = false}) =>
      _api.getMessengerConversations(
        search: search,
        includeArchived: includeArchived,
      );

  Future<ChatConversationModel> openByContext({
    required String contextType,
    required String contextId,
  }) => _api.openMessengerByContext(
    contextType: contextType,
    contextId: contextId,
  );

  Future<
    ({
      ChatConversationModel conversation,
      List<ChatMessageModel> messages,
      bool hasMore,
    })
  >
  fetchMessages(String conversationId, {int limit = 80, String? beforeId}) =>
      _api.getConversationMessages(
        conversationId,
        limit: limit,
        beforeId: beforeId,
      );

  Future<({ChatMessageModel message, ChatConversationModel conversation})>
  sendMessage(
    String conversationId, {
    String? body,
    String? photoDataUrl,
    String? clientTempId,
  }) => _api.sendMessengerMessage(
    conversationId,
    body: body,
    photoDataUrl: photoDataUrl,
    clientTempId: clientTempId,
  );
}
