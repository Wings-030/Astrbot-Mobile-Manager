// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_style.dart';
import 'chat_controls.dart';

class ChatTimeline extends StatelessWidget {
  const ChatTimeline({
    super.key,
    required this.controller,
    required this.messageCount,
    required this.messageBuilder,
    required this.empty,
    this.older,
  });

  final ScrollController controller;
  final int messageCount;
  final IndexedWidgetBuilder messageBuilder;
  final Widget empty;
  final Widget? older;

  @override
  Widget build(BuildContext context) {
    if (messageCount == 0 && older == null) return Center(child: empty);
    return ListView.builder(
      controller: controller,
      reverse: true,
      padding: const EdgeInsets.all(16),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: messageCount + (older == null ? 0 : 1),
      itemBuilder: (context, index) => index == messageCount
          ? older!
          : messageBuilder(context, messageCount - 1 - index),
    );
  }
}

class ChatBubbleFrame extends StatelessWidget {
  const ChatBubbleFrame({
    super.key,
    required this.fromUser,
    required this.children,
    this.onOptions,
    this.showOptions = false,
  });

  final bool fromUser;
  final List<Widget> children;
  final VoidCallback? onOptions;
  final bool showOptions;

  @override
  Widget build(BuildContext context) => Align(
    alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: math.min(580, MediaQuery.sizeOf(context).width * .86),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GestureDetector(
          onLongPress: onOptions,
          child: DecoratedBox(
            decoration: fromUser
                ? BoxDecoration(
                    color: CupertinoTheme.of(context).primaryColor
                        .withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(PreviewStyle.rowRadius),
                  )
                : PreviewStyle.cardDecoration(context),
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, showOptions ? 0 : 8, 8, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          fromUser ? '我' : 'AstrBot',
                          style: TextStyle(
                            color: PreviewStyle.secondaryText(context),
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (showOptions)
                        ChatIconButton(
                          label: '消息操作',
                          icon: CupertinoIcons.ellipsis,
                          onPressed: onOptions,
                        ),
                    ],
                  ),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
