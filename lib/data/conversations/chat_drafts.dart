// SPDX-License-Identifier: AGPL-3.0-or-later

/// Retained in memory per server and bound to its verified account.
class ChatDrafts {
  final _textByConversation = <String, String>{};
  String? _account;

  void bindAccount(String account) {
    if (_account == account) return;
    clear();
    _account = account;
  }

  String read(String conversationId) =>
      _textByConversation[conversationId] ?? '';

  void write(String conversationId, String text) {
    if (text.isEmpty) {
      _textByConversation.remove(conversationId);
    } else {
      _textByConversation[conversationId] = text;
    }
  }

  void clear() {
    _account = null;
    _textByConversation.clear();
  }
}
