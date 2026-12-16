import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../state/tracker_controller.dart';

class TemplateStrip extends StatelessWidget {
  final TrackerController controller;
  final VoidCallback onSettings;
  const TemplateStrip({
    super.key,
    required this.controller,
    required this.onSettings,
  });

  Future<void> _edit(BuildContext context, [String? existing]) async {
    String name = existing ?? '';
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final duplicate =
              existing == null && controller.templateNames.contains(name);
          return AlertDialog(
            scrollable: true,
            title: Text(existing ?? 'Шинэ загвар'),
            content: existing == null
                ? TextField(
                    autofocus: true,
                    maxLength: 28,
                    decoration: InputDecoration(
                      hintText: 'Жишээ нь Гэрээс ажил руу',
                      errorText: duplicate
                          ? 'Энэ нэрээр хадгалсан байна'
                          : null,
                    ),
                    onChanged: (value) => refresh(() => name = value.trim()),
                    onSubmitted: (_) {
                      if (!duplicate && name.isNotEmpty) {
                        Navigator.pop(ctx, 'save');
                      }
                    },
                  )
                : const Text(
                    'Одоогийн чиглэл, явах талыг энэ загварт шинэчилж хадгалах уу?',
                  ),
            actions: [
              if (existing != null)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'delete'),
                  child: const Text(
                    'Устгах',
                    style: TextStyle(color: AppTheme.danger),
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Болих'),
              ),
              FilledButton(
                onPressed:
                    name.isEmpty || duplicate || controller.activeRoutes.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, 'save'),
                child: Text(existing == null ? 'Хадгалах' : 'Шинэчлэх'),
              ),
            ],
          );
        },
      ),
    );
    if (action == null || !context.mounted) return;
    final success = action == 'delete'
        ? await controller.deleteTemplate(name)
        : await controller.saveTemplate(name);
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
              onTap: () => _edit(context),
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
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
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
        ),
      ),
    );
  }
}
