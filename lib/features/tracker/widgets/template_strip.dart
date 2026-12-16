import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../state/tracker_controller.dart';
import 'template_editor.dart';

class TemplateStrip extends StatelessWidget {
  final TrackerController controller;
  final VoidCallback onSettings;
  const TemplateStrip({
    super.key,
    required this.controller,
    required this.onSettings,
  });

  Future<void> _delete(BuildContext context, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('“$name” загварыг устгах уу?'),
        content: const Text(
          'Газрын зураг дээрх сонгосон чиглэлүүд хэвээр үлдэнэ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Болих'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Устгах'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final success = await controller.deleteTemplate(name);
    if (!success && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Загварыг устгаж чадсангүй.')),
      );
    }
  }

  void _edit(BuildContext context, String name) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => TemplateEditor(controller: controller, original: name),
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    String name = '';
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final duplicate = controller.templateNames.contains(name);
          final valid =
              name.isNotEmpty &&
              !duplicate &&
              controller.activeRoutes.isNotEmpty;
          return AlertDialog(
            scrollable: true,
            title: const Text('Шинэ загвар'),
            content: TextField(
              autofocus: true,
              maxLength: 28,
              decoration: InputDecoration(
                hintText: 'Жишээ нь Гэрээс ажил руу',
                errorText: duplicate ? 'Энэ нэрээр хадгалсан байна' : null,
              ),
              onChanged: (value) => refresh(() => name = value.trim()),
              onSubmitted: (_) {
                if (valid) Navigator.pop(ctx, true);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Болих'),
              ),
              FilledButton(
                onPressed: valid ? () => Navigator.pop(ctx, true) : null,
                child: const Text('Хадгалах'),
              ),
            ],
          );
        },
      ),
    );
    if (save != true || !context.mounted) return;
    final success = await controller.saveTemplate(name);
    if (!success && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Загварын өөрчлөлтийг хадгалж чадсангүй.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      child: Row(
        children: [
          _button(
            icon: Icons.settings_outlined,
            title: 'Тохиргоо',
            onTap: onSettings,
          ),
          if (controller.activeRoutes.isNotEmpty)
            _button(
              icon: Icons.add_rounded,
              title: 'Загвар хадгалах',
              label: 'Загвар',
              onTap: () => _create(context),
            ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final name in controller.templateNames)
                    _button(
                      title: 'Удаан дарж засах',
                      label: name,
                      active: controller.matchesTemplate(name),
                      onTap: () => controller.applyTemplate(name),
                      onLongPress: () => _edit(context, name),
                      onDelete: () => _delete(context, name),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button({
    IconData? icon,
    String? label,
    required String title,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
    VoidCallback? onDelete,
    bool active = false,
  }) {
    final color = active ? AppTheme.bgDark : AppTheme.textPrimary;
    return Padding(
      padding: const EdgeInsets.only(right: 5),
      child: Tooltip(
        message: title,
        triggerMode: TooltipTriggerMode.manual,
        child: Material(
          color: active ? AppTheme.accent : const Color(0xf20f172a),
          borderRadius: BorderRadius.circular(11),
          clipBehavior: Clip.antiAlias,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: onTap,
                onLongPress: onLongPress,
                child: Container(
                  height: 36,
                  padding: EdgeInsets.only(
                    left: 10,
                    right: onDelete == null ? 10 : 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null)
                        Icon(icon, size: 18, color: AppTheme.accent),
                      if (label != null)
                        Text(
                          label,
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (onLongPress != null)
                IconButton(
                  tooltip: '“$label” загварыг засах',
                  onPressed: onLongPress,
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 36,
                  ),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 17,
                    color: active ? AppTheme.bgDark : AppTheme.textMuted,
                  ),
                ),
              if (onDelete != null)
                IconButton(
                  tooltip: '“$label” загварыг устгах',
                  onPressed: onDelete,
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 36,
                  ),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: active ? AppTheme.bgDark : AppTheme.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
