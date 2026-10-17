import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CopyableValueBadge extends StatelessWidget {
  const CopyableValueBadge({
    super.key,
    required this.value,
    required this.copiedMessage,
    required this.copyTooltip,
    this.onCopied,
  });

  static const rowKey = Key('copyable_value_badge_row');
  static const valueAreaKey = Key('copyable_value_badge_value');
  static const copyButtonKey = Key('copyable_value_badge_button');

  final String value;
  final String copiedMessage;
  final String copyTooltip;
  final VoidCallback? onCopied;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: value));
    onCopied?.call();
    if (!context.mounted) {
      return;
    }

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(copiedMessage),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.primaryContainer,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: rowKey,
        onTap: () => _copy(context),
        child: SizedBox(
          height: 40,
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  key: valueAreaKey,
                  height: 40,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      child: Text(
                        value,
                        style: TextStyle(color: colors.onPrimaryContainer),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: copyButtonKey,
                onPressed: () => _copy(context),
                tooltip: copyTooltip,
                icon: Icon(
                  Icons.copy_rounded,
                  color: colors.onPrimaryContainer,
                ),
                iconSize: 19,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
