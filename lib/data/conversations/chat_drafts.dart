// SPDX-License-Identifier: AGPL-3.0-or-later

/// Owned by the verified Dashboard session. Free-form text stays in memory.
class ChatDrafts {
  final _textByConversation = <String, String>{};

  String read(String conversationId) =>
      _textByConversation[conversationId] ?? '';

  void write(String conversationId, String text) {
    if (text.isEmpty) {
      _textByConversation.remove(conversationId);
    } else {
      _textByConversation[conversationId] = text;
    }
  }

  void clear() => _textByConversation.clear();
}
