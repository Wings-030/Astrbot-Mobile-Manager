// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../core/api/astrbot_sdk.dart';
import 'chat_models.dart';

class ChatCommunicationRepository {
  ChatCommunicationRepository(this._sdk);

  final AstrBotSdk Function() _sdk;

  Future<DashboardWebSocket> voice(CancelToken cancellation) =>
      _sdk().openLiveChatWebSocket(
        options: ApiCallOptions(cancellation: cancellation),
      );

  Future<DashboardWebSocket> unified(CancelToken cancellation) =>
      _sdk().openUnifiedChatWebSocket(
        options: ApiCallOptions(cancellation: cancellation),
      );

  Future<List<String>> imBots() async {
    final data = chatObject(await _sdk().listImBots());
    final ids = data['bot_ids'];
    if (ids is! List)
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    return ids.whereType<String>().toList();
  }

  Future<void> sendIm(String origin, String text) async {
    await _sdk().sendImMessage(
      body: ImMessageRequest(umo: origin, message: text),
      options: const ApiCallOptions(
        retryOnReconnect: false,
        trackWriteOutcome: true,
      ),
    );
  }
}
