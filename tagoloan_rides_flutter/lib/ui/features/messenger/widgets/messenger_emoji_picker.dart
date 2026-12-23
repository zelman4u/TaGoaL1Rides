import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Supported Messenger message reactions (key -> emoji & label).
const List<({String key, String emoji, String label})> kMessengerReactions = [
  (key: 'like', emoji: '👍', label: 'Like'),
  (key: 'heart', emoji: '❤️', label: 'Heart'),
  (key: 'laugh', emoji: '😂', label: 'Laugh'),
  (key: 'surprised', emoji: '😮', label: 'Surprised'),
  (key: 'sad', emoji: '😢', label: 'Sad'),
  (key: 'angry', emoji: '😡', label: 'Angry'),
];

/// Full categorized Emoji Picker matching Messenger categories:
/// Frequently Used, Smileys & Emotions, People & Gestures, Food & Drinks,
/// Transportation, Objects, and Symbols.
class MessengerEmojiPicker extends StatefulWidget {
  const MessengerEmojiPicker({
    super.key,
    required this.onEmojiSelected,
    this.recentEmojis = const ['👍', '❤️', '😂', '🙏', '🏍️', '📍', '🍔', '✅'],
  });

  final ValueChanged<String> onEmojiSelected;
  final List<String> recentEmojis;

  @override
  State<MessengerEmojiPicker> createState() => _MessengerEmojiPickerState();
}

class _MessengerEmojiPickerState extends State<MessengerEmojiPicker> {
  int _categoryIndex = 0;

  static const _categories = <({String label, IconData icon, List<String> emojis})>[
    (
      label: 'Frequent',
      icon: Icons.access_time_rounded,
      emojis: ['👍', '❤️', '😂', '🙏', '😊', '🏍️', '📍', '🍔', '✅', '👌', '🔥', '🙌'],
    ),
    (
      label: 'Smileys',
      icon: Icons.emoji_emotions_outlined,
      emojis: [
        '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣',
        '😊', '😇', '🙂', '😉', '😍', '🥰', '😘', '😋',
        '😎', '🤩', '🥳', '😌', '🤔', '😮', '😯', '😲',
        '😳', '🥺', '😢', '😭', '😤', '😠', '😡', '🤯',
      ],
    ),
    (
      label: 'People',
      icon: Icons.pan_tool_alt_outlined,
      emojis: [
        '👍', '👎', '👌', '✌️', '🤞', '🤟', '🤘', '🤙',
        '👏', '🙌', '🫶', '🙏', '🤝', '👋', '🤚', '✋',
        '💪', '👀', '🧑', '👩', '👨', '🙋', '🙆', '💁',
      ],
    ),
    (
      label: 'Food',
      icon: Icons.fastfood_outlined,
      emojis: [
        '🍔', '🍟', '🍗', '🍕', '🌭', '🥪', '🌮', '🌯',
        '🍜', '🍝', '🍛', '🍚', '🍱', '🥟', '🍳', '🥐',
        '🍩', '🍪', '🎂', '🍰', '🧁', '☕', '🧋', '🥤',
      ],
    ),
    (
      label: 'Transport',
      icon: Icons.two_wheeler_rounded,
      emojis: [
        '🏍️', '🛵', '🚗', '🚕', '🚙', '🚐', '🚌', '🚚',
        '🚲', '🚦', '🛑', '⛽', '🛣️', '🗺️', '📍', '🧭',
        '🏠', '🏢', '🏥', '🏪', '🏫', '⛪', '🌉', '⏱️',
      ],
    ),
    (
      label: 'Objects',
      icon: Icons.shopping_bag_outlined,
      emojis: [
        '🛍️', '🛒', '📦', '🧾', '💵', '💳', '🪙', '📱',
        '📷', '🔦', '☂️', '☔', '🎒', '🧥', '🪖', '🔑',
        '💊', '🩹', '🧴', '🧻', '🎁', '✉️', '📝', '🔔',
      ],
    ),
    (
      label: 'Symbols',
      icon: Icons.favorite_border_rounded,
      emojis: [
        '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍',
        '✅', '❌', '⚠️', '❗', '❓', '💯', '🔥', '⭐',
        '✨', '🎉', '🎊', '☀️', '🌧️', '⛈️', '🌙', '⚡',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emojis = _categoryIndex == 0 && widget.recentEmojis.isNotEmpty
        ? widget.recentEmojis
        : _categories[_categoryIndex].emojis;

    return Container(
      height: 230,
      decoration: BoxDecoration(
        color: isDark ? BrandColors.darkSurface : const Color(0xFFF8FAFC),
        border: Border(
          top: BorderSide(
            color: isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F0),
          ),
        ),
      ),
      child: Column(
        children: [
          // Category Tabs
          SizedBox(
            height: 40,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              itemCount: _categories.length,
              itemBuilder: (_, i) {
                final cat = _categories[i];
                final active = i == _categoryIndex;
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _categoryIndex = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 2.5,
                          color: active ? BrandColors.primary : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Tooltip(
                      message: cat.label,
                      child: Icon(
                        cat.icon,
                        size: 19,
                        color: active ? BrandColors.primary : Colors.grey,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 44,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: emojis.length,
              itemBuilder: (_, i) {
                final emoji = emojis[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => widget.onEmojiSelected(emoji),
                  child: Center(
                    child: Text(emoji, style: const TextStyle(fontSize: 23)),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact floating Messenger-style reaction selector bar (6 reactions).
class MessengerReactionBar extends StatelessWidget {
  const MessengerReactionBar({
    super.key,
    required this.onSelect,
  });

  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: kMessengerReactions.map((r) {
          return InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => onSelect(r.key),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(r.emoji, style: const TextStyle(fontSize: 22)),
            ),
          );
        }).toList(),
      ),
    );
  }
}
