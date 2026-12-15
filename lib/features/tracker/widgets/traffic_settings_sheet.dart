import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../app/app_theme.dart';

/// Setup & legend sheet for TomTom Traffic Flow overlay (50,000 free tiles/day).
Future<void> showTrafficSettingsSheet({
  required BuildContext context,
  required String currentKey,
  required bool isTrafficEnabled,
  required Future<void> Function(String key, {bool enableTraffic}) onSaveKey,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => _TrafficSettingsSheetBody(
      currentKey: currentKey,
      isTrafficEnabled: isTrafficEnabled,
      onSaveKey: onSaveKey,
    ),
  );
}

class _TrafficSettingsSheetBody extends StatefulWidget {
  final String currentKey;
  final bool isTrafficEnabled;
  final Future<void> Function(String key, {bool enableTraffic}) onSaveKey;

  const _TrafficSettingsSheetBody({
    required this.currentKey,
    required this.isTrafficEnabled,
    required this.onSaveKey,
  });

  @override
  State<_TrafficSettingsSheetBody> createState() =>
      _TrafficSettingsSheetBodyState();
}

class _TrafficSettingsSheetBodyState extends State<_TrafficSettingsSheetBody> {
  late final TextEditingController _controller;
  bool _verifying = false;
  String? _statusError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentKey);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _verifyAndSave() async {
    final key = _controller.text.trim();
    if (key.isEmpty) {
      setState(() => _statusError = 'TomTom API key-ээ оруулна уу.');
      return;
    }
    setState(() {
      _verifying = true;
      _statusError = null;
    });

    try {
      // Test a single Ulaanbaatar traffic tile (z=12, x=3264, y=1425)
      final uri = Uri.parse(
        'https://api.tomtom.com/traffic/map/4/tile/flow/relative0/12/3264/1425.png'
        '?key=${Uri.encodeQueryComponent(key)}&tileSize=256',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 7));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        await widget.onSaveKey(key, enableTraffic: true);
        if (mounted) Navigator.of(context).pop();
      } else if (resp.statusCode == 401 || resp.statusCode == 403) {
        setState(() {
          _verifying = false;
          _statusError =
              'API key буруу эсвэл Traffic API эрх идэвхгүй байна (${resp.statusCode}).';
        });
      } else {
        setState(() {
          _verifying = false;
          _statusError = 'TomTom сервер хариу алдаа: HTTP ${resp.statusCode}';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _statusError = 'Шалгах үед сүлжээний алдаа гарлаа: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.traffic_rounded,
                    color: Color(0xFFF59E0B),
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Замын түгжрэл (TomTom)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (widget.currentKey.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: widget.isTrafficEnabled
                            ? const Color(0x2222C55E)
                            : const Color(0x2294A3B8),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        widget.isTrafficEnabled ? 'АСААЛТТАЙ' : 'УНТРААЛТТАЙ',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: widget.isTrafficEnabled
                              ? const Color(0xFF4ADE80)
                              : AppTheme.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              // Color legend
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.bgDark,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _LegendItem(color: Color(0xFF22C55E), label: 'Чөлөөтэй'),
                    _LegendItem(color: Color(0xFFEAB308), label: 'Удааширсан'),
                    _LegendItem(color: Color(0xFFEF4444), label: 'Түгжрэлтэй'),
                    _LegendItem(color: Color(0xFF991B1B), label: 'Хүнд түгжрэл'),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Үнэгүй API key авах (карт шаардахгүй, өдөрт 50,000 tile үнэгүй):',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '1. developer.tomtom.com руу орж үнэгүй бүртгүүлнэ\n'
                '2. Dashboard → Keys → API Key-ээ хуулж доор оруулна',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.textMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _controller,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  hintText: 'TomTom API Key оруулах...',
                  hintStyle: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 13,
                  ),
                  filled: true,
                  fillColor: AppTheme.bgDark,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _statusError = null);
                          },
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (_statusError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _statusError!,
                  style: const TextStyle(
                    color: Color(0xFFFCA5A5),
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  if (widget.currentKey.isNotEmpty)
                    TextButton(
                      onPressed: _verifying
                          ? null
                          : () async {
                              await widget.onSaveKey('', enableTraffic: false);
                              if (context.mounted) Navigator.of(context).pop();
                            },
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.danger,
                      ),
                      child: const Text('Key устгах'),
                    ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _verifying ? null : _verifyAndSave,
                    icon: _verifying
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(_verifying ? 'Шалгаж байна...' : 'Хадгалж асаах'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentDark,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppTheme.textPrimary),
        ),
      ],
    );
  }
}
