import 'package:abm_madrasa/core/theme/app_theme.dart';
import 'package:abm_madrasa/features/assistant/services/erp_ai_service.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Shows the Madrasa ERP AI Assistant modal or dialog depending on screen size.
void showErpAssistantModal(BuildContext context) {
  if (context.isDesktop) {
    showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (ctx) => const Dialog(
        alignment: Alignment.bottomRight,
        insetPadding: EdgeInsets.only(right: 24, bottom: 24, top: 60),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: SizedBox(
          width: 440,
          height: 620,
          child: ErpAssistantChatView(),
        ),
      ),
    );
  } else {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const FractionallySizedBox(
        heightFactor: 0.90,
        child: ErpAssistantChatView(),
      ),
    );
  }
}

class ErpAssistantChatView extends StatefulWidget {
  const ErpAssistantChatView({super.key});

  @override
  State<ErpAssistantChatView> createState() => _ErpAssistantChatViewState();
}

class _ErpAssistantChatViewState extends State<ErpAssistantChatView> {
  final _aiService = ErpAiService();
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();

  final List<ChatMessage> _messages = [];
  bool _isLoading = false;

  final List<String> _quickSuggestions = [
    '📝 How to mark attendance?',
    '🗓️ How does the Shift Planner work?',
    '📖 How to record Hifz Sabaq?',
    '📋 How to assign homework?',
    '📊 How to enter exam marks?',
    '📑 How to add progress reports?',
    '💾 How to download backup?',
    '💰 Where to see unpaid fees?',
    '🚌 How to manage transport?',
  ];

  @override
  void initState() {
    super.initState();
    _messages.add(
      ChatMessage(
        id: 'welcome',
        role: 'model',
        text:
            "**Assalamu Alaikum!** I am your Anas Bin Malik Madrasa ERP assistant.\n\nAsk me anything about using the system—attendance, Quran Hifz, homework, exams, student records, fees, or data backup!",
        timestamp: DateTime.now(),
        actions: [
          const AssistantAction(route: '/attendance', label: 'Attendance'),
          const AssistantAction(route: '/hifz', label: 'Hifz Tracker'),
          const AssistantAction(route: '/homework', label: 'Homework'),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutQuad,
        );
      }
    });
  }

  Future<void> _handleSend([String? presetText]) async {
    final text = (presetText ?? _textController.text).trim();
    if (text.isEmpty || _isLoading) return;

    _textController.clear();

    setState(() {
      _messages.add(
        ChatMessage(
          id: 'user_${DateTime.now().millisecondsSinceEpoch}',
          role: 'user',
          text: text,
          timestamp: DateTime.now(),
        ),
      );
      _isLoading = true;
    });
    _scrollToBottom();

    try {
      final reply = await _aiService.sendMessage(text);
      if (mounted) {
        setState(() {
          _messages.add(reply);
          _isLoading = false;
        });
        _scrollToBottom();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _messages.add(
            ChatMessage(
              id: 'err_${DateTime.now().millisecondsSinceEpoch}',
              role: 'model',
              text:
                  "I encountered an error reaching the server, but I am still available offline. Please ask your question again.",
              timestamp: DateTime.now(),
              isError: true,
            ),
          );
          _isLoading = false;
        });
        _scrollToBottom();
      }
    }
  }

  void _clearChat() {
    _aiService.clearHistory();
    setState(() {
      _messages.clear();
      _messages.add(
        ChatMessage(
          id: 'welcome_reset',
          role: 'model',
          text: "Chat cleared! How can I assist you with Madrasa ERP today?",
          timestamp: DateTime.now(),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
        border: AbmTokens.hairAll,
        boxShadow: AbmTokens.sheetShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Header
          _buildHeader(context),

          // Quick Suggestion Chips (if few messages)
          if (_messages.length <= 3) _buildSuggestionChips(context),

          // Message List
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(
                horizontal: AbmTokens.s16,
                vertical: AbmTokens.s12,
              ),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                return _buildMessageBubble(context, _messages[index]);
              },
            ),
          ),

          // Typing Indicator
          if (_isLoading) _buildTypingIndicator(context),

          // Input Bar
          _buildInputBar(context),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AbmTokens.s16,
        vertical: AbmTokens.s12,
      ),
      decoration: BoxDecoration(
        color: AbmTokens.brand,
        border: Border(
          bottom: BorderSide(color: AbmTokens.onBrand.withValues(alpha: 0.1)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AbmTokens.gold.withValues(alpha: 0.22),
              shape: BoxShape.circle,
              border: Border.all(color: AbmTokens.gold.withValues(alpha: 0.6)),
            ),
            child: const Icon(
              LucideIcons.sparkles,
              color: AbmTokens.gold,
              size: 20,
            ),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Madrasa Assistant',
                        style: AbmType.name.copyWith(color: AbmTokens.onBrand),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AbmTokens.s8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AbmTokens.gold.withValues(alpha: 0.25),
                        borderRadius: AbmTokens.brFull,
                      ),
                      child: Text(
                        'AI',
                        style: AbmType.badge.copyWith(color: AbmTokens.gold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Instant guide for teachers & staff',
                  style: AbmType.tiny.copyWith(
                    color: AbmTokens.onBrand.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
          ),
          AbmIconButton(
            icon: LucideIcons.rotateCcw,
            tooltip: 'Clear conversation',
            color: AbmTokens.onBrand.withValues(alpha: 0.75),
            onTap: _clearChat,
          ),
          AbmIconButton(
            icon: LucideIcons.x,
            tooltip: 'Close',
            color: AbmTokens.onBrand.withValues(alpha: 0.85),
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionChips(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, AbmTokens.s8),
      decoration: const BoxDecoration(
        color: AbmTokens.fill,
        border: AbmTokens.hairBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.helpCircle,
                  size: 13, color: AbmTokens.muted),
              const SizedBox(width: AbmTokens.s4),
              Text(
                'Frequently Asked Questions:',
                style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _quickSuggestions.map((q) {
                return Padding(
                  padding: const EdgeInsets.only(right: AbmTokens.s8),
                  child: AbmChip(
                    label: q,
                    onTap: () => _handleSend(q),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(BuildContext context, ChatMessage msg) {
    final isUser = msg.isUser;

    return Padding(
      padding: const EdgeInsets.only(bottom: AbmTokens.s12),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              width: 30,
              height: 30,
              margin: const EdgeInsets.only(right: AbmTokens.s8, top: 2),
              decoration: const BoxDecoration(
                color: AbmTokens.brand,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.sparkles,
                size: 15,
                color: AbmTokens.gold,
              ),
            ),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AbmTokens.s12,
                    vertical: AbmTokens.s12,
                  ),
                  decoration: BoxDecoration(
                    color: isUser ? AbmTokens.brand : AbmTokens.fill,
                    borderRadius: AbmTokens.br12,
                    border: Border.all(
                      color: isUser ? AbmTokens.brand : AbmTokens.hairline,
                    ),
                  ),
                  child: _buildFormattedText(
                    msg.text,
                    isUser ? AbmTokens.onBrand : AbmTokens.ink,
                  ),
                ),
                // Deep Link Action Buttons
                if (!isUser && msg.actions.isNotEmpty) ...[
                  const SizedBox(height: AbmTokens.s8),
                  Wrap(
                    spacing: AbmTokens.s8,
                    runSpacing: AbmTokens.s8,
                    children: msg.actions.map((act) {
                      return AbmButton(
                        label: act.label,
                        kind: AbmButtonKind.secondary,
                        icon: LucideIcons.arrowUpRight,
                        onPressed: () {
                          // Close dialog and navigate
                          Navigator.of(context).pop();
                          context.go(act.route);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: AbmTokens.s8),
            Container(
              width: 30,
              height: 30,
              margin: const EdgeInsets.only(top: 2),
              decoration: BoxDecoration(
                color: AbmTokens.gold.withValues(alpha: 0.2),
                shape: BoxShape.circle,
                border: Border.all(color: AbmTokens.gold),
              ),
              child: const Icon(
                LucideIcons.user,
                size: 15,
                color: AbmTokens.brand,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Simple rich text parser for bold `**` and line breaks
  Widget _buildFormattedText(String text, Color defaultColor) {
    final lines = text.split('\n');
    final spans = <InlineSpan>[];

    final baseStyle = AbmType.body.copyWith(color: defaultColor);
    final boldStyle =
        AbmType.body.copyWith(color: defaultColor, fontWeight: FontWeight.w700);

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final regex = RegExp(r'\*\*(.*?)\*\*');
      int lastIndex = 0;

      for (final match in regex.allMatches(line)) {
        if (match.start > lastIndex) {
          spans.add(
            TextSpan(
              text: line.substring(lastIndex, match.start),
              style: baseStyle,
            ),
          );
        }
        spans.add(
          TextSpan(
            text: match.group(1),
            style: boldStyle,
          ),
        );
        lastIndex = match.end;
      }

      if (lastIndex < line.length) {
        spans.add(
          TextSpan(
            text: line.substring(lastIndex),
            style: baseStyle,
          ),
        );
      }

      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return SelectableText.rich(
      TextSpan(children: spans),
    );
  }

  Widget _buildTypingIndicator(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: AbmTokens.s16, bottom: AbmTokens.s12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
            decoration: BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: AbmTokens.br12,
              border: AbmTokens.hairAll,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AbmTokens.brand,
                  ),
                ),
                const SizedBox(width: AbmTokens.s8),
                Text(
                  'Gemini is typing...',
                  style: AbmType.tiny,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, AbmTokens.s12),
      decoration: const BoxDecoration(
        color: AbmTokens.canvas,
        border: AbmTokens.hairTop,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _textController,
              focusNode: _focusNode,
              style: AbmType.body,
              decoration: InputDecoration(
                hintText: 'Ask how to do anything in the ERP...',
                hintStyle: AbmType.secondary,
                filled: true,
                fillColor: AbmTokens.fill,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AbmTokens.s16,
                  vertical: AbmTokens.s12,
                ),
                border: const OutlineInputBorder(
                  borderRadius: AbmTokens.br12,
                  borderSide: BorderSide(color: AbmTokens.hairline),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderRadius: AbmTokens.br12,
                  borderSide: BorderSide(color: AbmTokens.hairline),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: AbmTokens.br12,
                  borderSide: BorderSide(color: AbmTokens.brand),
                ),
              ),
              onSubmitted: (_) => _handleSend(),
            ),
          ),
          const SizedBox(width: AbmTokens.s8),
          AbmIconButton(
            icon: LucideIcons.send,
            tooltip: 'Send',
            color: _isLoading
                ? AbmTokens.brand.withValues(alpha: 0.5)
                : AbmTokens.brand,
            onTap: () => _handleSend(),
          ),
        ],
      ),
    );
  }
}
